import Foundation
import Flutter
import TPStreamsSDK
import AVKit

class NativePlayerView: NSObject, FlutterPlatformView, NativePlayerApi {
    private static let defaultOfflineLicenseExpireDays = 15
    private static let secondsPerDay: Double = 24.0 * 60.0 * 60.0
    private static let offlineLicenseRenewalTimeout: TimeInterval = 30.0

    var viewId: Int64
    var player: TPAVPlayer! {
        didSet {
            guard let player = player else { return }
            player.onError = sendPlayerErrorEvent
        }
    }
    var playerViewController: TPStreamPlayerViewController?
    private var delegateProxy: TPStreamPlayerViewControllerDelegateProxy!
    private var configBuilder = TPStreamPlayerConfigurationBuilder()
    private var playerState: PlayerState = .unknown {
        didSet {
            playerListener.onPlaybackStateChanged(state:playerState.rawValue, completion: handleFlutterCallResult)
        }
    }
 
    private let initializationListener: NativePlayerInitializationListener
    private let playerListener: NativePlayerListener
    private var currentItemChangeObservation: NSKeyValueObservation!
    private var observedItem: AVPlayerItem?
    private var isInitialized = false
    private let messenger: FlutterBinaryMessenger
    private let registrar: FlutterPluginRegistrar
    private var pendingOfflineLicenseRenewal: ((String?, Double?) -> Void)?
    private var offlineLicenseRenewalTimeoutWorkItem: DispatchWorkItem?
    private var offlineLicenseDurationSeconds: Double = Double(NativePlayerView.defaultOfflineLicenseExpireDays) * NativePlayerView.secondsPerDay

    func view() -> UIView {
        return playerViewController?.view ?? UIView()
    }

    init(frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?, binaryMessenger messenger: FlutterBinaryMessenger, registrar: FlutterPluginRegistrar) {
        self.viewId = viewId
        self.messenger = messenger
        self.registrar = registrar
        initializationListener = NativePlayerInitializationListener(binaryMessenger: messenger, messageChannelSuffix: "\(viewId)")
        playerListener = NativePlayerListener(binaryMessenger: messenger, messageChannelSuffix: "\(viewId)")
        
        super.init()

        if let args = args as? [String: Any], let assetId = args["assetId"] as? String {
            let isOfflinePlayback = args["isOfflinePlayback"] as? Bool ?? false
            let autoPlay = args["autoPlay"] as? Bool ?? true
            offlineLicenseDurationSeconds = Self.offlineLicenseDurationSeconds(from: args)

            if isOfflinePlayback {
                player = TPAVPlayer(offlineAssetId: assetId)
                player.onRequestOfflineLicenseRenewal = { [weak self] assetId, completion in
                    DispatchQueue.main.async {
                        guard let self = self else {
                            completion(nil, nil)
                            return
                        }

                        self.failPendingOfflineLicenseRenewal()
                        self.pendingOfflineLicenseRenewal = completion
                        let timeout = DispatchWorkItem { [weak self] in
                            self?.failPendingOfflineLicenseRenewal()
                        }
                        self.offlineLicenseRenewalTimeoutWorkItem = timeout
                        DispatchQueue.main.asyncAfter(
                            deadline: .now() + Self.offlineLicenseRenewalTimeout,
                            execute: timeout
                        )
                        self.playerListener.handleAccessTokenExpiration(
                            videoId: assetId,
                            completion: { [weak self] result in
                                if case .failure = result {
                                    DispatchQueue.main.async {
                                        self?.failPendingOfflineLicenseRenewal()
                                    }
                                }
                            }
                        )
                    }
                }
            } else {
                let accessToken = args["accessToken"] as? String
                let resolution = args["resolution"] as? Int
                player = TPAVPlayer(assetID: assetId, accessToken: accessToken) { [weak self] error in
                    guard let self = self, error == nil, let resolution = resolution else { return }
                    if let quality = self.player?.availableVideoQualities.first(where: { $0.resolution == "\(resolution)p" }) {
                        self.player?.changeVideoQuality(to: quality)
                    }
                }
            }
            
            playerViewController = TPStreamPlayerViewController()
            playerViewController!.player = player
            
            if autoPlay {
                player.play()
            }
        }
        
        let apiWrapper = NativePlayerApiWrapper(target: self)
        NativePlayerApiSetup.setUp(binaryMessenger: messenger, api: apiWrapper, messageChannelSuffix: "\(viewId)")
        configurePlayerViewController(args: args)
        self.observePlayerStatusChange()
        
        if let player = player, player.currentItem != nil {
            notifyPlayerCreated()
        } else {
            self.observeCurrentItemChanges()
        }
    }
    
    private func configurePlayerViewController(args: Any?) {
        guard let args = args as? [String: Any] else { return }
        
        let showDownloadOption = (args["showDownloadOption"] as? Bool) ?? false
        let startInFullscreen = (args["startInFullscreen"] as? Bool) ?? false
        let metadata = args["metadata"] as? [String: String]
        let userId = args["userId"] as? String
        
        let playerPreferences = args["playerPreferences"] as? [Any]
        configBuilder.setLicenseDurationSeconds(offlineLicenseDurationSeconds)
        
        if showDownloadOption || metadata != nil || startInFullscreen || playerPreferences != nil || userId != nil {
            if showDownloadOption {
                configBuilder.showDownloadOption()
            }

            if startInFullscreen {
                configBuilder.setStartInFullscreen(true)
            }
            
            if let metadata = metadata {
                let metadataAny = metadata as [String: Any]
                configBuilder.setDownloadMetadata(metadataAny)
            }
            
            if let userId = userId {
                configBuilder.setUserId(userId)
            }
            
            if let prefsList = playerPreferences,
               let prefs = TPStreamsPlayerPreferences.fromList(prefsList) {
                
                configBuilder.enableFullscreen(prefs.enableFullscreen)
                configBuilder.enablePlaybackSpeed(prefs.enablePlaybackSpeed)
                configBuilder.enableCaptions(prefs.enableCaptions)
                configBuilder.showResolutionOptions(prefs.showResolutionOptions)
                configBuilder.enableSeekButtons(prefs.enableSeekButtons)
                
                if let seekBarColor = prefs.seekBarColor {
                    let color = UIColor(argb: Int(seekBarColor))
                    configBuilder.setprogressBarThumbColor(color)
                    configBuilder.setwatchedProgressTrackColor(color)
                }
            }
            
            playerViewController?.config = configBuilder.build()
        }
        delegateProxy = TPStreamPlayerViewControllerDelegateProxy(target: self)
        playerViewController?.delegate = delegateProxy
    }
 
     private func observeCurrentItemChanges(){
         // Register KVO to detect currentItem changes (for async online playback)
         currentItemChangeObservation = player.observe(\.currentItem, options: [.new]) { [weak self] (player, _) in
             guard let self = self else { return }
             self.observePlayerBufferingStatusChange()
             notifyPlayerCreated()
         }
     }
     
     private func observePlayerStatusChange(){
         player.addObserver(self, forKeyPath: #keyPath(TPAVPlayer.timeControlStatus), options: .new, context: nil)
     }
         
     private func observePlayerBufferingStatusChange(){
         guard let item = player.currentItem, item !== observedItem else { return }
         
         if let oldItem = observedItem {
             oldItem.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.isPlaybackLikelyToKeepUp))
             oldItem.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.isPlaybackBufferEmpty))
             oldItem.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.status))
             NotificationCenter.default.removeObserver(self, name: NSNotification.Name.AVPlayerItemDidPlayToEndTime, object: oldItem)
         }
         
         item.addObserver(self, forKeyPath: #keyPath(AVPlayerItem.isPlaybackLikelyToKeepUp), options: .new, context: nil)
         item.addObserver(self, forKeyPath: #keyPath(AVPlayerItem.isPlaybackBufferEmpty), options: .new, context: nil)
         item.addObserver(self, forKeyPath: #keyPath(AVPlayerItem.status), options: .new, context: nil)
         NotificationCenter.default.addObserver(self, selector:#selector(self.playerDidFinishPlaying), name: NSNotification.Name.AVPlayerItemDidPlayToEndTime, object: item)
        
         observedItem = item
     }
 
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        guard let keyPath = keyPath else { return }
        
        switch keyPath {
        case #keyPath(TPAVPlayer.timeControlStatus):
            if let player = object as? TPAVPlayer {
                playerListener.onIsPlayingChanged(
                    isPlaying: player.timeControlStatus == .playing,
                    completion: handleFlutterCallResult
                )
            }
        case #keyPath(AVPlayerItem.isPlaybackLikelyToKeepUp), #keyPath(AVPlayerItem.isPlaybackBufferEmpty):
            if let playerItem = object as? AVPlayerItem {
                handleBufferStatusChange(of: playerItem, keyPath: keyPath)
            }
        case #keyPath(AVPlayerItem.status):
            if player.currentItem?.status == .readyToPlay {
                playerState = .ready
            }
        default:
            break
        }
    }
 
    @objc private func playerDidFinishPlaying() { playerState = .ended }

     private func handleBufferStatusChange(of playerItem: AVPlayerItem, keyPath: String) {
         switch keyPath {
         case #keyPath(AVPlayerItem.isPlaybackBufferEmpty):
             if playerItem.isPlaybackBufferEmpty {
                 playerState = .buffering
             }
         case #keyPath(AVPlayerItem.isPlaybackLikelyToKeepUp):
             if playerItem.isPlaybackLikelyToKeepUp {
                 playerState = .ready
             }
         default:
             break
         }
     }

        
    func play() throws {
        player.play()
    }
    
    func pause() throws {
        player.pause()
    }
    
    func seek(position: Int64) throws {
        player.seek(to: CMTime(value: CMTimeValue(position), timescale: 1000))
    }
    
    func setPlaybackSpeed(speed: Double) throws {
        player.rate = Float(speed)
    }
    
    func getDuration() throws -> Int64 {
        let duration = player.currentItem?.duration.seconds ?? 0.0
        if duration.isFinite && !duration.isNaN {
            return Int64(duration * 1000)
        }
        return 0
    }
    
    func getCurrentTime() throws -> Int64 {
        return Int64(player.currentTime().seconds * 1000)
    }
    
    func dispose() throws {
        failPendingOfflineLicenseRenewal()
        NativePlayerApiSetup.setUp(binaryMessenger: messenger, api: nil, messageChannelSuffix: "\(viewId)")
        playerViewController?.delegate = nil
        
        guard player != nil else { return }
        player.pause()
        removeObservers()
        player = nil
    }
    
    func resolveAccessToken(newAccessToken: String) {
        // The iOS SDK requests a renewed offline license through
        // `onRequestOfflineLicenseRenewal`. The existing Flutter callback
        // supplies the renewed credential through this method.
        guard !newAccessToken.isEmpty else {
            failPendingOfflineLicenseRenewal()
            return
        }

        guard let completion = pendingOfflineLicenseRenewal else {
            NSLog("No pending offline license renewal request")
            return
        }

        offlineLicenseRenewalTimeoutWorkItem?.cancel()
        offlineLicenseRenewalTimeoutWorkItem = nil
        pendingOfflineLicenseRenewal = nil
        completion(newAccessToken, offlineLicenseDurationSeconds)
    }

    func setMaxResolution(resolution: Int64) {
        // No-op: iOS does not currently support setMaxResolution
        NSLog("setMaxResolution is currently not supported on iOS and will be ignored.")
    }

    func setVideoResolution(resolution: Int64) throws {
        let target = "\(resolution)p"
        if let quality = player?.availableVideoQualities.first(where: { $0.resolution == target }) {
            player?.changeVideoQuality(to: quality)
        }
    }

    func enterFullScreen() {
        playerViewController?.enterFullScreen()
    }

    func exitFullScreen() {
        playerViewController?.exitFullScreen()
    }

    func enableAutoFullscreenOnRotate() throws {
        playerViewController?.autoFullScreenOnRotate = true
    }

    func disableAutoFullscreenOnRotate() throws {
        playerViewController?.autoFullScreenOnRotate = false
    }

    func setWatermarks(watermarks: [FlutterBaseWatermarkConfig]) throws {
        guard let playerViewController else {
            throw PigeonError(code: "player-not-initialized", message: "Player not initialized", details: nil)
        }

        configBuilder.setWatermarks(watermarks.compactMap { $0.toNative(registrar: registrar) })
        playerViewController.config = configBuilder.build()
    }

    func clearWatermarks() throws {
        guard let playerViewController else {
            throw PigeonError(code: "player-not-initialized", message: "Player not initialized", details: nil)
        }

        configBuilder.setWatermarks([])
        playerViewController.config = configBuilder.build()
    }

    func sendPlayerErrorEvent(_ error: Error, sentryIssueId: String?) {
        if let tpStreamPlayerError = error as? TPStreamPlayerError {
            playerListener.onPlayerError(error:tpStreamPlayerError.message, completion: handleFlutterCallResult)
        }
    }
    
    deinit {
        // Only runs if dispose() was never called (e.g. view removed without Flutter teardown).
        // If dispose() already ran, player is nil and these are harmless no-ops.
        failPendingOfflineLicenseRenewal()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        removeObservers()
    }

    private func failPendingOfflineLicenseRenewal() {
        offlineLicenseRenewalTimeoutWorkItem?.cancel()
        offlineLicenseRenewalTimeoutWorkItem = nil

        guard let completion = pendingOfflineLicenseRenewal else { return }
        pendingOfflineLicenseRenewal = nil
        completion(nil, nil)
    }

    private static func offlineLicenseDurationSeconds(from args: [String: Any]) -> Double {
        guard let days = args["offlineLicenseExpireDays"] as? Int,
              days > 0 else {
            return Double(Self.defaultOfflineLicenseExpireDays) * Self.secondsPerDay
        }
        return Double(days) * Self.secondsPerDay
    }
    
    func removeObservers() {
        guard player != nil else { return }
        currentItemChangeObservation?.invalidate()
        player.removeObserver(self, forKeyPath: #keyPath(TPAVPlayer.timeControlStatus))
        
        if let item = observedItem {
            item.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.isPlaybackLikelyToKeepUp))
            item.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.isPlaybackBufferEmpty))
            item.removeObserver(self, forKeyPath: #keyPath(AVPlayerItem.status))
            NotificationCenter.default.removeObserver(self, name: NSNotification.Name.AVPlayerItemDidPlayToEndTime, object: item)
            observedItem = nil
        }
    }

    private func handleFlutterCallResult(_ result: Result<Void, PigeonError>) {
        if case .failure(let error) = result {
            NSLog("Failed to call flutter from native: \(error.localizedDescription)")
        }
    }

    private func onFullScreenChanged(isFullScreen: Bool) {
        playerListener.onFullScreenChanged(isFullScreen: isFullScreen, completion: handleFlutterCallResult)
    }

    private func notifyPlayerCreated() {
        if !isInitialized {
            initializationListener.onNativePlayerCreated(platformViewId: viewId, completion: handleFlutterCallResult)
            isInitialized = true
        }
    }
}

private enum PlayerState : String{
    case buffering = "buffering",
         ready = "ready",
         ended = "ended",
         unknown = "unknown"
}


extension NativePlayerView {
    func didEnterFullScreenMode() {
        onFullScreenChanged(isFullScreen: true)
    }
    
    func didExitFullScreenMode() {
        onFullScreenChanged(isFullScreen: false)
    }

    func willEnterFullScreenMode() {
        playerListener.beforeFullScreenEnter(completion: handleFlutterCallResult)
    }

    func willExitFullScreenMode() {
        playerListener.beforeFullScreenExit(completion: handleFlutterCallResult)
    }

    func didTapReplay() {
        playerListener.notifyReplay(completion: handleFlutterCallResult)
    }
}

class TPStreamPlayerViewControllerDelegateProxy: NSObject, TPStreamPlayerViewControllerDelegate {
    weak var target: NativePlayerView?
    init(target: NativePlayerView) {
        self.target = target
    }
    func didEnterFullScreenMode() { target?.didEnterFullScreenMode() }
    func didExitFullScreenMode() { target?.didExitFullScreenMode() }
    func willEnterFullScreenMode() { target?.willEnterFullScreenMode() }
    func willExitFullScreenMode() { target?.willExitFullScreenMode() }
    func didTapReplay() { target?.didTapReplay() }
}

class NativePlayerApiWrapper: NativePlayerApi {
    private static let disposedError = PigeonError(code: "player-disposed", message: "Player view has been disposed", details: nil)

    weak var target: NativePlayerView?
    init(target: NativePlayerView) { self.target = target }

    private func requirePlayer() throws -> NativePlayerView {
        guard let target, target.player != nil else { throw Self.disposedError }
        return target
    }

    func play() throws { try requirePlayer().play() }
    func pause() throws { try requirePlayer().pause() }
    func seek(position: Int64) throws { try requirePlayer().seek(position: position) }
    func setPlaybackSpeed(speed: Double) throws { try requirePlayer().setPlaybackSpeed(speed: speed) }
    func getDuration() throws -> Int64 { return try requirePlayer().getDuration() }
    func getCurrentTime() throws -> Int64 { return try requirePlayer().getCurrentTime() }
    func dispose() throws { try target?.dispose() }
    func resolveAccessToken(newAccessToken: String) { target?.resolveAccessToken(newAccessToken: newAccessToken) }
    func setMaxResolution(resolution: Int64) { target?.setMaxResolution(resolution: resolution) }
    func setVideoResolution(resolution: Int64) throws { try requirePlayer().setVideoResolution(resolution: resolution) }
    func enterFullScreen() { target?.enterFullScreen() }
    func exitFullScreen() { target?.exitFullScreen() }
    func enableAutoFullscreenOnRotate() throws { try requirePlayer().enableAutoFullscreenOnRotate() }
    func disableAutoFullscreenOnRotate() throws { try requirePlayer().disableAutoFullscreenOnRotate() }
    func setWatermarks(watermarks: [FlutterBaseWatermarkConfig]) throws { try requirePlayer().setWatermarks(watermarks: watermarks) }
    func clearWatermarks() throws { try requirePlayer().clearWatermarks() }
}

// MARK: - Watermark Converters
private extension FlutterBaseWatermarkConfig {
    func toNative(registrar: FlutterPluginRegistrar) -> BaseWatermarkConfig? {
        text?.toNative() ?? image?.toNative(registrar: registrar)
    }
}

private extension FlutterTextWatermarkConfig {
    func toNative() -> TextWatermarkConfig {
        TextWatermarkConfig(
            text: text,
            x: x,
            y: y,
            color: color,
            textSize: textSize,
            opacity: opacity,
            animation: animation?.toNative()
        )
    }
}

private extension FlutterImageWatermarkConfig {
    func toNative(registrar: FlutterPluginRegistrar) -> ImageWatermarkConfig {
        let source: ImageWatermarkSource
        if let assetPath = assetPath {
            let key = registrar.lookupKey(forAsset: assetPath)
            source = .asset(key)
        } else if let bytes = bytes {
            source = .bytes(bytes.data)
        } else {
            source = .url(imageUrl)
        }

        return ImageWatermarkConfig(
            source: source,
            width: Double(width),
            height: Double(height),
            x: x,
            y: y,
            opacity: opacity,
            showWhenControlsVisible: showWhenControlsVisible,
            cornerRadius: cornerRadius,
            animation: animation?.toNative()
        )
    }
}

private extension FlutterWatermarkAnimation {
    func toNative() -> WatermarkAnimation {
        WatermarkAnimation(
            type: type == .pingPong ? .pingPong : .random,
            duration: duration
        )
    }
}

