import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';

import 'package:record_platform_interface/record_platform_interface.dart';

const _parecordBin = 'parecord';
const _ffmpegBin = 'ffmpeg';

class RecordLinux extends RecordPlatform {
  static void registerWith() {
    RecordPlatform.instance = RecordLinux();
  }

  RecordState _state = RecordState.stop;
  String? _path;
  StreamController<RecordState>? _stateStreamCtrl;
  Process? _parecordProcess;
  Process? _ffmpegProcess;
  StreamController<List<int>>? _inputPcmController;
  double _currentAmplitude = -160.0;
  double _maxAmplitude = -160.0;

  @override
  Future<void> create(String recorderId) async {}

  @override
  Future<void> dispose(String recorderId) async {
    await _stateStreamCtrl?.close();
    _stateStreamCtrl = null;
    await stop(recorderId);
  }

  @override
  Future<Amplitude> getAmplitude(String recorderId) {
    return Future.value(
      Amplitude(current: _currentAmplitude, max: _maxAmplitude),
    );
  }

  @override
  Future<bool> hasPermission(String recorderId, {bool request = true}) {
    return Future.value(true);
  }

  @override
  Future<bool> isEncoderSupported(
    String recorderId,
    AudioEncoder encoder,
  ) async {
    switch (encoder) {
      case AudioEncoder.aacLc:
      case AudioEncoder.flac:
      case AudioEncoder.opus:
      case AudioEncoder.wav:
        return true;
      default:
        return false;
    }
  }

  @override
  Future<bool> isPaused(String recorderId) {
    return Future.value(_state == RecordState.pause);
  }

  @override
  Future<bool> isRecording(String recorderId) {
    return Future.value(_state == RecordState.record);
  }

  @override
  Future<void> pause(String recorderId) async {
    if (_state == RecordState.record) {
      _parecordProcess?.kill(ProcessSignal.sigstop);
      _updateState(RecordState.pause);
    }
  }

  @override
  Future<void> resume(String recorderId) async {
    if (_state == RecordState.pause) {
      _parecordProcess?.kill(ProcessSignal.sigcont);
      _updateState(RecordState.record);
    }
  }

  @override
  Future<void> start(
    String recorderId,
    RecordConfig config, {
    required String path,
  }) async {
    await stop(recorderId);
    await _supportedOrThrow(recorderId, config);
    _deleteFile(path);

    final args = _getParecordArgs(config, path: null, canEncode: false);
    _parecordProcess = await Process.start(_parecordBin, args);
    _startFfmpegWithAmplitudeMonitoring(config, _parecordProcess!, path);

    _path = path;
    _updateState(RecordState.record);
  }

  @override
  Future<Stream<Uint8List>> startStream(
    String recorderId,
    RecordConfig config,
  ) async {
    await stop(recorderId);

    final args = _getParecordArgs(config);
    _parecordProcess = await Process.start(_parecordBin, args);

    _updateState(RecordState.record);

    return _parecordProcess!.stdout.map((list) {
      final data = (list is Uint8List) ? list : Uint8List.fromList(list);
      _calculateAmplitude(data);
      return data;
    });
  }

  @override
  Future<String?> stop(String recorderId) async {
    final path = _path;

    await _inputPcmController?.close();
    _inputPcmController = null;

    _parecordProcess?.kill();
    _parecordProcess = null;

    if (_ffmpegProcess case final process?) {
      await process.exitCode;
      _ffmpegProcess = null;
    }

    _path = null;
    _currentAmplitude = -160.0;
    _maxAmplitude = -160.0;

    _updateState(RecordState.stop);
    return path;
  }

  @override
  Future<void> cancel(String recorderId) async {
    final path = await stop(recorderId);
    _deleteFile(path);
  }

  @override
  Future<List<InputDevice>> listInputDevices(String recorderId) async {
    final outStreamCtrl = StreamController<List<int>>();
    final out = <String>[];
    outStreamCtrl.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((chunk) => out.add(chunk));

    try {
      await _callPactl(
        ['list', 'sources'],
        recorderId: recorderId,
        outStreamCtrl: outStreamCtrl,
      );
      return _parseInputDevices(out);
    } finally {
      outStreamCtrl.close();
    }
  }

  @override
  Stream<RecordState> onStateChanged(String recorderId) {
    _stateStreamCtrl ??= StreamController.broadcast();
    return _stateStreamCtrl!.stream;
  }

  void _deleteFile(String? path) {
    if (path == null) return;
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  }

  Future<void> _supportedOrThrow(String recorderId, RecordConfig config) async {
    final supported = await isEncoderSupported(recorderId, config.encoder);
    if (!supported) throw Exception('${config.encoder} is not supported.');
  }

  List<String> _getParecordArgs(
    RecordConfig config, {
    String? path,
    bool canEncode = false,
  }) {
    final numChannels = config.numChannels.clamp(1, 2);
    return [
      '--raw',
      '--format=s16le',
      '--rate=${config.sampleRate}',
      '--channels=$numChannels',
      '--latency-msec=100',
      if (config.device != null) '--device=${config.device!.id}',
      if (config.autoGain) '--property=auto_gain_control=1',
      if (config.echoCancel) '--property=echo_cancellation=1',
      if (config.noiseSuppress) '--property=noise_suppression=1',
      if (canEncode) ...[
        '--file-format=${config.encoder.name}',
        if (path case final p?) p,
      ],
    ];
  }

  List<String> _getFfmpegEncoderSettings(
      AudioEncoder encoder, String path, int bitRate) {
    switch (encoder) {
      case AudioEncoder.aacLc:
        return ['-c:a', 'aac', '-b:a', '${bitRate / 1000}k', path];
      case AudioEncoder.wav:
        return ['-c:a', 'pcm_s16le', '-f', 'wav', path];
      case AudioEncoder.flac:
        return ['-c:a', 'flac', path];
      case AudioEncoder.opus:
        return ['-c:a', 'libopus', '-b:a', '${bitRate / 1000}k', path];
      case AudioEncoder.pcm16bits:
        return ['-c:a', 'copy', '-f', 's16le', path];
      default:
        return [];
    }
  }

  Future<void> _callPactl(
    List<String> arguments, {
    required String recorderId,
    StreamController<List<int>>? outStreamCtrl,
    VoidCallback? onStarted,
    bool consumeOutput = true,
  }) async {
    final process = await Process.start('pactl', arguments);
    onStarted?.call();

    if (consumeOutput) {
      final out = outStreamCtrl ?? StreamController<List<int>>();
      if (outStreamCtrl == null) out.stream.listen((_) {});
      final err = StreamController<List<int>>();
      err.stream.listen((_) {});

      await Future.wait([
        out.addStream(process.stdout),
        err.addStream(process.stderr),
      ]);

      if (outStreamCtrl == null) out.close();
      err.close();
    }
  }

  List<InputDevice> _parseInputDevices(List<String> output) {
    final devices = <InputDevice>[];
    String? currentDeviceId;
    String? currentDeviceName;

    for (final line in output) {
      if (line.startsWith('Source #')) {
        if (currentDeviceId != null && currentDeviceName != null) {
          if (!currentDeviceName.startsWith('Monitor of')) {
            devices.add(InputDevice(id: currentDeviceId, label: currentDeviceName));
          }
        }
      } else if (line.trim().startsWith('node.name')) {
        currentDeviceId = line.split('=')[1].trim();
      } else if (line.trim().startsWith('Name:')) {
        currentDeviceName = line.split(':')[1].trim();
      } else if (line.trim().startsWith('Description:')) {
        currentDeviceName = line.split(':')[1].trim();
      }
    }

    if (currentDeviceId != null && currentDeviceName != null) {
      if (!currentDeviceName.startsWith('Monitor of')) {
        devices.add(InputDevice(id: currentDeviceId, label: currentDeviceName));
      }
    }

    return devices;
  }

  void _updateState(RecordState state) {
    if (_state == state) return;
    _state = state;
    if (_stateStreamCtrl case final controller? when controller.hasListener) {
      controller.add(state);
    }
  }

  void _calculateAmplitude(Uint8List data) {
    if (data.isEmpty) return;

    double maxSample = 0;
    for (int i = 0; i < data.length - 1; i += 2) {
      int sample = data[i] | (data[i + 1] << 8);
      if (sample > 32767) sample -= 65536;
      final absSample = sample.abs().toDouble();
      if (absSample > maxSample) maxSample = absSample;
    }

    if (maxSample > 0) {
      _currentAmplitude = 20 * (log(maxSample / 32767.0) / ln10);
    } else {
      _currentAmplitude = -160.0;
    }

    if (_currentAmplitude > _maxAmplitude) _maxAmplitude = _currentAmplitude;
  }

  Future<void> _startFfmpegWithAmplitudeMonitoring(
    RecordConfig config,
    Process parecordProc,
    String path,
  ) async {
    final numChannels = config.numChannels.clamp(1, 2);
    final ffmpegArgs = [
      '-f', 's16le',
      '-ar', config.sampleRate.toString(),
      '-ac', '$numChannels',
      '-i', '-',
      ..._getFfmpegEncoderSettings(config.encoder, path, config.bitRate),
    ];

    _ffmpegProcess = await Process.start(_ffmpegBin, ffmpegArgs);
    _inputPcmController = StreamController<List<int>>();

    parecordProc.stdout.listen((data) {
      _calculateAmplitude(Uint8List.fromList(data));
      final ctrl = _inputPcmController;
      if (ctrl != null && !ctrl.isClosed) ctrl.add(data);
    }, onDone: () => _inputPcmController?.close());

    _inputPcmController!.stream.pipe(_ffmpegProcess!.stdin);
  }
}
