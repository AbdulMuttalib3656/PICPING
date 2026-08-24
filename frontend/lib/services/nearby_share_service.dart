import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:nearby_service/nearby_service.dart';

/// Wraps the `nearby_service` plugin (Wi-Fi Direct on Android) for fully
/// offline, peer-to-peer photo transfer - no backend, no internet.
/// Android-only by design, matching the original spec's accepted limitation.
class NearbyShareService {
  static NearbyService? _instance;

  static void _assertSupportedPlatform() {
    if (kIsWeb || !Platform.isAndroid) {
      throw UnsupportedError(
        'Nearby Sharing is only available on Android. '
        'It relies on Wi-Fi Direct APIs not available on Web or iOS.',
      );
    }
  }

  static NearbyService get instance {
    _assertSupportedPlatform();
    _instance ??= NearbyService.getInstance();
    return _instance!;
  }

  /// Must be called once before anything else.
  static Future<void> initialize() async {
    _assertSupportedPlatform();
    await instance.initialize(data: const NearbyInitializeData());
  }

  /// Requests Wi-Fi Direct permissions (location + nearby devices) and
  /// checks Wi-Fi is enabled. Returns true only if both succeed.
  static Future<bool> requestPermissionsAndCheckWifi() async {
    _assertSupportedPlatform();
    final granted = await instance.android?.requestPermissions() ?? false;
    if (!granted) return false;
    final wifiOn = await instance.android?.checkWifiService() ?? false;
    return wifiOn;
  }

  static Future<bool> startDiscovery() async {
    _assertSupportedPlatform();
    return instance.discover();
  }

  static Stream<List<NearbyDevice>> peersStream() {
    _assertSupportedPlatform();
    return instance.getPeersStream();
  }

  static Future<bool> connect(NearbyDevice device) async {
    _assertSupportedPlatform();
    return instance.connect(device);
  }

  static Stream<NearbyDevice?> connectedDeviceStream(NearbyDevice device) {
    _assertSupportedPlatform();
    return instance.getConnectedDeviceStream(device);
  }

  static Future<void> startCommunicationChannel({
    required String deviceId,
    required void Function(ReceivedNearbyMessage message) onMessage,
    required void Function(ReceivedNearbyFilesPack pack) onFiles,
  }) async {
    _assertSupportedPlatform();
    await instance.startCommunicationChannel(
      NearbyCommunicationChannelData(
        deviceId,
        messagesListener: NearbyServiceMessagesListener(onData: onMessage),
        filesListener: NearbyServiceFilesListener(onData: onFiles),
      ),
    );
  }

  /// Sends a file (by local path) to the connected device as a file
  /// request. The receiver must accept it before the transfer begins.
  static void sendFileRequest({
    required NearbyDeviceInfo receiver,
    required String filePath,
  }) {
    _assertSupportedPlatform();
    instance.send(
      OutgoingNearbyMessage(
        content: NearbyMessageFilesRequest.create(
          files: [NearbyFileInfo(path: filePath)],
        ),
        receiver: receiver,
      ),
    );
  }

  /// Accepts (or declines) an incoming file request.
  static void respondToFileRequest({
    required NearbyDeviceInfo receiver,
    required String requestId,
    required bool isAccepted,
  }) {
    _assertSupportedPlatform();
    instance.send(
      OutgoingNearbyMessage(
        receiver: receiver,
        content: NearbyMessageFilesResponse(id: requestId, isAccepted: isAccepted),
      ),
    );
  }
}