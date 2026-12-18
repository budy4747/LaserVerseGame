extends Node

signal rewarded_ad_ready_changed(is_ready: bool)
signal rewarded_ad_state_changed(state: int, message: String)
signal rewarded_ad_finished
signal ad_fullscreen_started
signal ad_fullscreen_ended
signal privacy_options_changed(is_required: bool)
signal banner_visibility_changed(is_visible: bool, reserved_height: float)

enum RewardedState { LOADING, READY, UNAVAILABLE }

# Centralized AdMob configuration.
const PRODUCTION_REWARDED_AD_UNIT_ID := "ca-app-pub-8722390598065302/9359931252"
const PRODUCTION_INTERSTITIAL_AD_UNIT_ID := "ca-app-pub-8722390598065302/2602951211"
const PRODUCTION_BANNER_AD_UNIT_ID := ""

const TEST_REWARDED_AD_UNIT_ID := "ca-app-pub-3940256099942544/5224354917"
const TEST_INTERSTITIAL_AD_UNIT_ID := "ca-app-pub-3940256099942544/1033173712"
const TEST_BANNER_AD_UNIT_ID := "ca-app-pub-3940256099942544/6300978111"

const INTERSTITIAL_MIN_LEVEL := 11
const COMPLETIONS_PER_INTERSTITIAL := 5
const INTERSTITIAL_COOLDOWN_SECONDS := 180.0
const CONSENT_TIMEOUT_SECONDS := 10.0
const SDK_INIT_TIMEOUT_SECONDS := 25.0
const INITIAL_AD_RETRY_SECONDS := 5.0
const MAX_AD_RETRY_SECONDS := 300.0
const BANNER_RESERVED_HEIGHT := 64.0

var use_test_ads: bool = OS.is_debug_build()
var custom_rewarded_ad_unit_id := PRODUCTION_REWARDED_AD_UNIT_ID
var custom_interstitial_ad_unit_id := PRODUCTION_INTERSTITIAL_AD_UNIT_ID
var custom_banner_ad_unit_id := PRODUCTION_BANNER_AD_UNIT_ID

var tag_for_child_directed_treatment: int = RequestConfiguration.TagForChildDirectedTreatment.UNSPECIFIED
var tag_for_under_age_of_consent: int = RequestConfiguration.TagForUnderAgeOfConsent.UNSPECIFIED
var max_ad_content_rating: String = RequestConfiguration.MAX_AD_CONTENT_RATING_G

var rewarded_ad: RewardedAd
var interstitial_ad: InterstitialAd
var banner_view: AdView
var _rewarded_loader: RewardedAdLoader
var _interstitial_loader: InterstitialAdLoader

var _pending_reward_callback: Callable
var _interstitial_finished_callback: Callable
var _completed_since_interstitial := 0
var _last_interstitial_unix := 0
var _interstitial_save_manager
var _interstitial_save_path := ""

var _ads_initialized := false
var _sdk_initialized := false
var _consent_request_pending := false
var _consent_attempt := 0
var _rewarded_load_pending := false
var _interstitial_load_pending := false
var _sdk_initialization_pending := false
var _sdk_initialization_attempt := 0
var _rewarded_retry_attempt := 0
var _interstitial_retry_attempt := 0
var _consent_retry_attempt := 0

var _fullscreen_ad_active := false
var _rewarded_showing := false
var _reward_earned_for_current_ad := false
var _banner_allowed_on_screen := false
var _banner_loaded := false
var _banner_visible := false
var _banner_reserved_height := BANNER_RESERVED_HEIGHT

var rewarded_load_message := ""
var rewarded_state: int = RewardedState.LOADING
var privacy_options_required := false

var rewarded_ad_ready: bool:
	get:
		return rewarded_ad != null


func _ready() -> void:
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	# The plugin supplies visible mock ads inside the editor, but has no UMP
	# consent mock. Use the preview backend there; exported builds still require
	# mobile platform consent before the real SDK can request ads.
	if OS.has_feature("editor"):
		_ads_initialized = true
		_start_ads_sdk()
		return
	if OS.get_name() != "Android" and OS.get_name() != "iOS":
		_set_rewarded_state(RewardedState.UNAVAILABLE, "Ads are only available on mobile devices.")
		return
	_request_consent()


func set_use_test_ads(enabled: bool) -> void:
	use_test_ads = enabled


func configure_privacy(child_directed: int, under_age: int, rating: String = RequestConfiguration.MAX_AD_CONTENT_RATING_G) -> void:
	tag_for_child_directed_treatment = child_directed
	tag_for_under_age_of_consent = under_age
	max_ad_content_rating = rating
	if _sdk_initialized:
		_apply_request_configuration()


func is_fullscreen_ad_active() -> bool:
	return _fullscreen_ad_active


func restore_interstitial_state(save_data: Dictionary, save_manager = null, save_path: String = "") -> void:
	_completed_since_interstitial = maxi(0, int(save_data.get("interstitial_completion_count", 0)))
	_last_interstitial_unix = maxi(0, int(save_data.get("last_interstitial_unix", 0)))
	_interstitial_save_manager = save_manager
	_interstitial_save_path = save_path


func is_rewarded_loading() -> bool:
	return rewarded_state == RewardedState.LOADING


func _set_rewarded_state(new_state: int, message: String = "") -> void:
	rewarded_state = new_state
	rewarded_load_message = message
	rewarded_ad_state_changed.emit(new_state, message)
	rewarded_ad_ready_changed.emit(new_state == RewardedState.READY)


func _request_consent() -> void:
	if _consent_request_pending or _ads_initialized:
		return
	_consent_request_pending = true
	_consent_attempt += 1
	var attempt := _consent_attempt
	_set_rewarded_state(RewardedState.LOADING, "Checking privacy settings…")
	var request := ConsentRequestParameters.new()
	var consent_info := UserMessagingPlatform.consent_information
	consent_info.update(request, _on_consent_updated, _on_consent_update_failed)
	if is_inside_tree():
		get_tree().create_timer(CONSENT_TIMEOUT_SECONDS).timeout.connect(func() -> void:
			if attempt != _consent_attempt or not _consent_request_pending:
				return
			_consent_request_pending = false
			push_warning("AdMob consent request timed out; continuing with SDK initialization.")
			_initialize_ads_after_consent_failure()
		, CONNECT_ONE_SHOT)


func _on_consent_updated() -> void:
	_consent_request_pending = false
	_consent_retry_attempt = 0
	_refresh_privacy_options_status()
	var consent_info := UserMessagingPlatform.consent_information
	if consent_info.get_is_consent_form_available():
		UserMessagingPlatform.load_consent_form(_on_consent_form_loaded, _on_consent_form_load_failed)
	else:
		_initialize_if_consent_allows_ads()


func _on_consent_update_failed(error: FormError) -> void:
	_consent_request_pending = false
	push_warning("AdMob consent update failed (%d): %s" % [error.error_code, error.message])
	_refresh_privacy_options_status()
	_initialize_ads_after_consent_failure()


func _on_consent_form_loaded(form: ConsentForm) -> void:
	var consent_info := UserMessagingPlatform.consent_information
	if consent_info.get_consent_status() == ConsentInformation.ConsentStatus.REQUIRED:
		form.show(_on_consent_form_dismissed)
	else:
		_initialize_if_consent_allows_ads()


func _on_consent_form_load_failed(error: FormError) -> void:
	push_warning("AdMob consent form failed to load (%d): %s" % [error.error_code, error.message])
	_refresh_privacy_options_status()
	_initialize_ads_after_consent_failure()


func _on_consent_form_dismissed(error: FormError) -> void:
	if error != null:
		push_warning("AdMob consent form error (%d): %s" % [error.error_code, error.message])
	_refresh_privacy_options_status()
	_initialize_ads_after_consent_failure()


func _initialize_ads_after_consent_failure() -> void:
	if _ads_initialized:
		return
	var status := UserMessagingPlatform.consent_information.get_consent_status()
	if status not in [ConsentInformation.ConsentStatus.NOT_REQUIRED, ConsentInformation.ConsentStatus.OBTAINED]:
		# Keep the game fully playable offline, but never request ads until UMP
		# confirms that this device may request them.
		_set_rewarded_state(RewardedState.UNAVAILABLE, "Ads are waiting for privacy consent.")
		_schedule_consent_retry()
		return
	_ads_initialized = true
	_start_ads_sdk()


func _initialize_if_consent_allows_ads() -> void:
	if _ads_initialized:
		return
	var status := UserMessagingPlatform.consent_information.get_consent_status()
	if status not in [ConsentInformation.ConsentStatus.NOT_REQUIRED, ConsentInformation.ConsentStatus.OBTAINED]:
		push_warning("AdMob is waiting for valid consent; no ad requests will be made.")
		_set_rewarded_state(RewardedState.UNAVAILABLE, "Consent is required to load ads.")
		_schedule_consent_retry()
		return
	_ads_initialized = true
	_start_ads_sdk()


func _schedule_consent_retry() -> void:
	if not is_inside_tree() or _consent_request_pending or _ads_initialized:
		return
	var delay := minf(INITIAL_AD_RETRY_SECONDS * pow(2.0, float(_consent_retry_attempt)), MAX_AD_RETRY_SECONDS)
	_consent_retry_attempt += 1
	get_tree().create_timer(delay).timeout.connect(_request_consent, CONNECT_ONE_SHOT)


func _apply_request_configuration() -> void:
	var config := RequestConfiguration.new()
	config.max_ad_content_rating = max_ad_content_rating
	config.tag_for_child_directed_treatment = tag_for_child_directed_treatment
	config.tag_for_under_age_of_consent = tag_for_under_age_of_consent
	MobileAds.set_request_configuration(config)


func _start_ads_sdk() -> void:
	if _sdk_initialized or _sdk_initialization_pending:
		return
	_sdk_initialization_pending = true
	_sdk_initialization_attempt += 1
	var attempt := _sdk_initialization_attempt
	_set_rewarded_state(RewardedState.LOADING, "Initializing ads…")
	_apply_request_configuration()
	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = func(initialization_status: InitializationStatus) -> void:
		if attempt != _sdk_initialization_attempt:
			return
		_sdk_initialization_pending = false
		_sdk_initialized = true
		for adapter_name in initialization_status.adapter_status_map:
			var adapter_status: AdapterStatus = initialization_status.adapter_status_map[adapter_name]
			if adapter_status.initialization_state != AdapterStatus.InitializationState.READY:
				push_warning("AdMob adapter %s did not initialize: %s" % [adapter_name, adapter_status.description])
		_rewarded_loader = RewardedAdLoader.new()
		_interstitial_loader = InterstitialAdLoader.new()
		_load_rewarded_ad()
		_load_interstitial_ad()
		if _banner_allowed_on_screen:
			_ensure_banner_loaded()
	MobileAds.initialize(listener)
	if is_inside_tree():
		get_tree().create_timer(SDK_INIT_TIMEOUT_SECONDS).timeout.connect(func() -> void:
			if attempt != _sdk_initialization_attempt or _sdk_initialized:
				return
			_sdk_initialization_pending = false
			var timeout_msg := "AdMob SDK initialization timed out. Check network or Android plugin config."
			push_error(timeout_msg)
			_set_rewarded_state(RewardedState.UNAVAILABLE, timeout_msg)
		, CONNECT_ONE_SHOT)


func _load_rewarded_ad() -> void:
	if not _ads_initialized or not _sdk_initialized or _rewarded_loader == null or rewarded_ad != null or _rewarded_load_pending:
		return
	_rewarded_load_pending = true
	_set_rewarded_state(RewardedState.LOADING, "Loading rewarded ad…")
	var callback := RewardedAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: RewardedAd) -> void:
		_rewarded_load_pending = false
		_rewarded_retry_attempt = 0
		rewarded_ad = ad
		var full_screen_callback := FullScreenContentCallback.new()
		full_screen_callback.on_ad_dismissed_full_screen_content = _on_rewarded_ad_closed
		full_screen_callback.on_ad_failed_to_show_full_screen_content = _on_rewarded_ad_failed_to_show
		rewarded_ad.full_screen_content_callback = full_screen_callback
		_set_rewarded_state(RewardedState.READY, "")
	callback.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_rewarded_load_pending = false
		var formatted := _format_load_error(error)
		push_warning("Rewarded ad failed to load: %s" % formatted)
		_set_rewarded_state(RewardedState.UNAVAILABLE, formatted)
		_schedule_ad_retry(true)
	_rewarded_loader.load(_rewarded_ad_unit_id(), AdRequest.new(), callback)


func retry_rewarded_ad_load() -> void:
	if rewarded_ad != null:
		_set_rewarded_state(RewardedState.READY, "")
		return
	if _sdk_initialized:
		if not _rewarded_load_pending:
			_load_rewarded_ad()
	elif _ads_initialized:
		_start_ads_sdk()
	else:
		_request_consent()


func _rewarded_ad_unit_id() -> String:
	if use_test_ads or custom_rewarded_ad_unit_id.is_empty():
		return TEST_REWARDED_AD_UNIT_ID
	return custom_rewarded_ad_unit_id


func _interstitial_ad_unit_id() -> String:
	if use_test_ads or custom_interstitial_ad_unit_id.is_empty():
		return TEST_INTERSTITIAL_AD_UNIT_ID
	return custom_interstitial_ad_unit_id


func _banner_ad_unit_id() -> String:
	if use_test_ads or custom_banner_ad_unit_id.is_empty():
		return TEST_BANNER_AD_UNIT_ID
	return custom_banner_ad_unit_id


func show_rewarded_ad(on_reward_earned: Callable) -> bool:
	if _fullscreen_ad_active or rewarded_ad == null or not on_reward_earned.is_valid():
		return false
	_fullscreen_ad_active = true
	_rewarded_showing = true
	_reward_earned_for_current_ad = false
	_pending_reward_callback = on_reward_earned
	_hide_banner_internal()
	ad_fullscreen_started.emit()

	var reward_listener := OnUserEarnedRewardListener.new()
	reward_listener.on_user_earned_reward = func(_rewarded_item: RewardedItem) -> void:
		if _reward_earned_for_current_ad:
			return
		_reward_earned_for_current_ad = true
		var cb := _pending_reward_callback
		_pending_reward_callback = Callable()
		if cb.is_valid():
			cb.call()
	rewarded_ad.show(reward_listener)
	return true


func _on_rewarded_ad_closed() -> void:
	# PoingGodotAdMob dispatches both on_user_earned_reward and
	# on_ad_dismissed_full_screen_content via call_deferred. Deferring close
	# finalization ensures a queued reward callback still runs before cleanup.
	call_deferred("_finalize_rewarded_ad_close")


func _finalize_rewarded_ad_close() -> void:
	if not _rewarded_showing:
		return
	_rewarded_showing = false
	_fullscreen_ad_active = false
	_pending_reward_callback = Callable()
	_destroy_rewarded_ad()
	ad_fullscreen_ended.emit()
	rewarded_ad_finished.emit()
	_sync_banner_visibility()
	_load_rewarded_ad()


func _on_rewarded_ad_failed_to_show(error: AdError) -> void:
	push_warning("Rewarded ad failed to show: %s" % error.message)
	_rewarded_showing = false
	_fullscreen_ad_active = false
	_pending_reward_callback = Callable()
	_destroy_rewarded_ad()
	_set_rewarded_state(RewardedState.UNAVAILABLE, "Rewarded ad failed to show: " + error.message)
	ad_fullscreen_ended.emit()
	rewarded_ad_finished.emit()
	_sync_banner_visibility()
	_load_rewarded_ad()


func _destroy_rewarded_ad() -> void:
	if rewarded_ad == null:
		return
	rewarded_ad.destroy()
	rewarded_ad = null
	if not _rewarded_load_pending:
		_set_rewarded_state(RewardedState.LOADING, "Loading next rewarded ad…")


func _load_interstitial_ad() -> void:
	if not _ads_initialized or not _sdk_initialized or _interstitial_loader == null or interstitial_ad != null or _interstitial_load_pending:
		return
	_interstitial_load_pending = true
	var callback := InterstitialAdLoadCallback.new()
	callback.on_ad_loaded = func(ad: InterstitialAd) -> void:
		_interstitial_load_pending = false
		_interstitial_retry_attempt = 0
		interstitial_ad = ad
		var full_screen_callback := FullScreenContentCallback.new()
		full_screen_callback.on_ad_dismissed_full_screen_content = _on_interstitial_closed
		full_screen_callback.on_ad_failed_to_show_full_screen_content = _on_interstitial_failed_to_show
		interstitial_ad.full_screen_content_callback = full_screen_callback
	callback.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_interstitial_load_pending = false
		push_warning("Interstitial ad failed to load: %s" % _format_load_error(error))
		_schedule_ad_retry(false)
	_interstitial_loader.load(_interstitial_ad_unit_id(), AdRequest.new(), callback)


func _format_load_error(error: LoadAdError) -> String:
	var response_id := "unavailable"
	if error.response_info != null and not error.response_info.response_id.is_empty():
		response_id = error.response_info.response_id
	return "code=%d domain=%s response_id=%s message=%s" % [error.code, error.domain, response_id, error.message]


func _schedule_ad_retry(rewarded: bool) -> void:
	if not _ads_initialized or not is_inside_tree():
		return
	var attempt := _rewarded_retry_attempt if rewarded else _interstitial_retry_attempt
	if rewarded:
		_rewarded_retry_attempt += 1
	else:
		_interstitial_retry_attempt += 1
	var delay := minf(INITIAL_AD_RETRY_SECONDS * pow(2.0, float(attempt)), MAX_AD_RETRY_SECONDS)
	var timer := get_tree().create_timer(delay)
	if rewarded:
		timer.timeout.connect(_load_rewarded_ad, CONNECT_ONE_SHOT)
	else:
		timer.timeout.connect(_load_interstitial_ad, CONNECT_ONE_SHOT)


func note_level_completed(level_id: int = INTERSTITIAL_MIN_LEVEL, newly_completed: bool = true, save_manager = null, save_path: String = "") -> void:
	if not newly_completed or level_id < INTERSTITIAL_MIN_LEVEL:
		return
	if save_manager != null:
		_interstitial_save_manager = save_manager
		_interstitial_save_path = save_path
	_completed_since_interstitial += 1
	_persist_interstitial_state()


func should_offer_interstitial(level_id: int = INTERSTITIAL_MIN_LEVEL) -> bool:
	if _fullscreen_ad_active or level_id < INTERSTITIAL_MIN_LEVEL:
		return false
	if _completed_since_interstitial < COMPLETIONS_PER_INTERSTITIAL or not is_interstitial_cooldown_over():
		return false
	return interstitial_ad != null


func is_interstitial_cooldown_over(now_unix: int = -1) -> bool:
	if _last_interstitial_unix <= 0:
		return true
	var current_unix := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var seconds_since_last := maxf(0.0, float(current_unix - _last_interstitial_unix))
	return seconds_since_last >= INTERSTITIAL_COOLDOWN_SECONDS


func show_interstitial(on_finished: Callable, level_id: int = INTERSTITIAL_MIN_LEVEL) -> bool:
	if not should_offer_interstitial(level_id) or not on_finished.is_valid():
		return false
	_fullscreen_ad_active = true
	_interstitial_finished_callback = on_finished
	_completed_since_interstitial = 0
	_last_interstitial_unix = int(Time.get_unix_time_from_system())
	_persist_interstitial_state()
	_hide_banner_internal()
	ad_fullscreen_started.emit()
	interstitial_ad.show()
	return true


func _persist_interstitial_state() -> void:
	if _interstitial_save_manager == null:
		return
	_interstitial_save_manager.data["interstitial_completion_count"] = _completed_since_interstitial
	_interstitial_save_manager.data["last_interstitial_unix"] = _last_interstitial_unix
	if not _interstitial_save_path.is_empty():
		_interstitial_save_manager.save(_interstitial_save_path)


func _on_interstitial_closed() -> void:
	_finish_interstitial()


func _on_interstitial_failed_to_show(error: AdError) -> void:
	push_warning("Interstitial ad failed to show: %s" % error.message)
	_finish_interstitial()


func _finish_interstitial() -> void:
	_fullscreen_ad_active = false
	if interstitial_ad != null:
		interstitial_ad.destroy()
		interstitial_ad = null
	var finished := _interstitial_finished_callback
	_interstitial_finished_callback = Callable()
	ad_fullscreen_ended.emit()
	_sync_banner_visibility()
	_load_interstitial_ad()
	if finished.is_valid():
		finished.call()


func set_banner_screen_allowed(allowed: bool) -> void:
	_banner_allowed_on_screen = allowed
	_sync_banner_visibility()


func reserved_banner_height() -> float:
	if not _banner_allowed_on_screen or _fullscreen_ad_active:
		return 0.0
	if OS.get_name() != "Android" and OS.get_name() != "iOS" and not OS.has_feature("editor"):
		return 0.0
	return _banner_reserved_height


func _sync_banner_visibility() -> void:
	if _banner_allowed_on_screen and not _fullscreen_ad_active:
		if _sdk_initialized:
			_ensure_banner_loaded()
			if banner_view != null and _banner_loaded and not _banner_visible:
				banner_view.show()
				_banner_visible = true
		banner_visibility_changed.emit(_banner_visible, reserved_banner_height())
	else:
		_hide_banner_internal()
		banner_visibility_changed.emit(false, 0.0)


func _ensure_banner_loaded() -> void:
	if banner_view != null or not _sdk_initialized:
		return
	var adaptive_size := AdSize.get_current_orientation_anchored_adaptive_banner_ad_size(AdSize.FULL_WIDTH)
	if adaptive_size.height <= 0:
		adaptive_size = AdSize.BANNER
	_banner_reserved_height = maxf(BANNER_RESERVED_HEIGHT, float(adaptive_size.height) + 14.0)
	banner_view = AdView.new(_banner_ad_unit_id(), adaptive_size, AdPosition.BOTTOM)
	banner_view.ad_listener.on_ad_loaded = func() -> void:
		_banner_loaded = true
		if _banner_allowed_on_screen and not _fullscreen_ad_active:
			banner_view.show()
			_banner_visible = true
			banner_visibility_changed.emit(true, reserved_banner_height())
		else:
			banner_view.hide()
			_banner_visible = false
	banner_view.ad_listener.on_ad_failed_to_load = func(error: LoadAdError) -> void:
		_banner_loaded = false
		_banner_visible = false
		push_warning("Banner ad failed to load: %s" % _format_load_error(error))
	banner_view.load_ad(AdRequest.new())
	banner_visibility_changed.emit(false, reserved_banner_height())


func _on_viewport_size_changed() -> void:
	if not _banner_allowed_on_screen or not _sdk_initialized or _fullscreen_ad_active:
		return
	if banner_view != null:
		banner_view.destroy()
		banner_view = null
	_banner_loaded = false
	_banner_visible = false
	_ensure_banner_loaded()


func _hide_banner_internal() -> void:
	if banner_view != null and _banner_visible:
		banner_view.hide()
	_banner_visible = false


func _refresh_privacy_options_status() -> void:
	var status := UserMessagingPlatform.consent_information.get_privacy_options_requirement_status()
	var required := status == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED
	if required != privacy_options_required:
		privacy_options_required = required
		privacy_options_changed.emit(required)


func show_privacy_options() -> void:
	if not privacy_options_required:
		return
	UserMessagingPlatform.show_privacy_options_form(func(_error: FormError) -> void:
		_refresh_privacy_options_status()
	)
