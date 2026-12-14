import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../services/ai_bridge.dart';
import '../../services/screening_classification.dart';
import '../widgets.dart';

enum EyeScanStatus { notScanned, scanning, completed, failed }

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  final picker = ImagePicker();
  final detector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: true,
      enableClassification: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.12,
    ),
  );
  final stillImageDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: true,
      enableClassification: true,
      performanceMode: FaceDetectorMode.accurate,
      minFaceSize: 0.05,
    ),
  );
  CameraController? camera;
  List<CameraDescription> cameras = [];
  XFile? leftPhoto;
  XFile? rightPhoto;
  XFile? pairedFacePhoto;
  String mode = 'live';
  String visionMode = 'Near';
  String instruction = 'Center your face and keep the selected eye visible.';
  String? cameraError;
  int eyeStep = 0;
  int cameraIndex = 0;
  bool switchingCamera = false;
  bool processingFrame = false;
  bool capturing = false;
  bool processingUpload = false;
  bool processingPairedUpload = false;
  bool finishRequested = false;
  bool detectionFailed = false;
  DateTime? stableSince;
  Rect? lastFaceBounds;
  double framingProgress = 0;
  double faceFitProgress = 0;
  double minimumZoom = 1;
  double maximumZoom = 1;
  double currentZoom = 1;
  final Map<String, EyeScanStatus> eyeStatuses = {
    'Left Eye': EyeScanStatus.notScanned,
    'Right Eye': EyeScanStatus.notScanned,
  };
  final Map<String, String> eyeResults = {};
  final Map<String, String> eyeErrors = {};
  bool leftLandmarkVisible = false;
  bool rightLandmarkVisible = false;

  String get _eyeName => eyeStep == 0 ? 'Left Eye' : 'Right Eye';

  Map<String, Rect> _eyeRegions(Face face) {
    // Keep ML Kit's face-relative anatomical labels; never infer eye identity
    // from horizontal position, which is ambiguous for mirrored previews.
    final left = face.landmarks[FaceLandmarkType.leftEye];
    final right = face.landmarks[FaceLandmarkType.rightEye];
    return {
      if (left != null) 'Left Eye': _eyeCrop(face, left),
      if (right != null) 'Right Eye': _eyeCrop(face, right),
    };
  }

  void _setEyeStatus(
    String eye,
    EyeScanStatus status, {
    String? result,
    String? error,
  }) {
    if (!mounted) return;
    setState(() {
      eyeStatuses[eye] = status;
      if (result != null) eyeResults[eye] = result;
      if (error != null) {
        eyeErrors[eye] = error;
      } else if (status != EyeScanStatus.failed) {
        eyeErrors.remove(eye);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  @override
  void dispose() {
    detector.close();
    stillImageDetector.close();
    camera?.dispose();
    super.dispose();
  }

  Future<void> _initializeCamera({int? index}) async {
    if (switchingCamera || !mounted) return;
    switchingCamera = true;
    final oldCamera = camera;
    camera = null;
    if (mounted) {
      setState(() {
        cameraError = null;
        stableSince = null;
        framingProgress = 0;
        instruction = 'Center your face and keep the selected eye visible.';
        if (eyeStatuses[_eyeName] != EyeScanStatus.completed) {
          eyeStatuses[_eyeName] = EyeScanStatus.scanning;
        }
      });
    }

    if (oldCamera != null) {
      try {
        if (oldCamera.value.isStreamingImages) {
          await oldCamera.stopImageStream();
        }
      } catch (_) {
        // The controller may already be closing after a camera switch.
      }
      await oldCamera.dispose();
    }

    CameraController? next;
    try {
      cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException(
          'no-camera',
          'No camera is available on this device.',
        );
      }
      final initialIndex =
          index ??
          cameras.indexWhere(
            (camera) => camera.lensDirection == CameraLensDirection.back,
          );
      cameraIndex = (initialIndex < 0 ? 0 : initialIndex)
          .clamp(0, cameras.length - 1)
          .toInt();
      next = CameraController(
        cameras[cameraIndex],
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.nv21,
      );
      await next.initialize();
      try {
        await next.setFocusMode(FocusMode.auto);
      } catch (error) {
        debugPrint('Automatic camera focus is unavailable: $error');
      }
      try {
        minimumZoom = await next.getMinZoomLevel();
        final deviceMaximum = await next.getMaxZoomLevel();
        maximumZoom = deviceMaximum < minimumZoom
            ? minimumZoom
            : deviceMaximum > 2.0
            ? 2.0
            : deviceMaximum;
        currentZoom = minimumZoom;
        await next.setZoomLevel(currentZoom);
      } catch (error) {
        minimumZoom = 1;
        maximumZoom = 1;
        currentZoom = 1;
        debugPrint('Camera zoom controls unavailable: $error');
      }
      if (!mounted) {
        await next.dispose();
        return;
      }
      camera = next;
      await next.startImageStream(_processCameraFrame);
      if (mounted) setState(() {});
    } on CameraException catch (error) {
      await next?.dispose();
      if (mounted) {
        setState(() {
          camera = null;
          cameraError = error.description ?? error.code;
        });
      }
    } catch (error) {
      await next?.dispose();
      if (mounted) {
        setState(() {
          camera = null;
          cameraError = error.toString();
        });
      }
    } finally {
      switchingCamera = false;
    }
  }

  Future<void> _switchCamera() async {
    if (switchingCamera || capturing) return;
    if (cameras.length < 2) {
      _showMessage('This device does not have another camera to switch to.');
      return;
    }
    await _initializeCamera(index: (cameraIndex + 1) % cameras.length);
  }

  Future<void> _setZoom(double value) async {
    final controller = camera;
    if (controller == null) return;
    final zoom = value.clamp(minimumZoom, maximumZoom).toDouble();
    setState(() => currentZoom = zoom);
    try {
      await controller.setZoomLevel(zoom);
    } catch (error) {
      if (!mounted) return;
      setState(() => currentZoom = minimumZoom);
      _showMessage('Camera zoom is unavailable: $error');
    }
  }

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    final controller = camera;
    if (controller == null || image.planes.length != 1) return null;

    final rawFormat = image.format.raw;
    if (rawFormat is! int) return null;
    final format = InputImageFormatValue.fromRawValue(rawFormat);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }

    final deviceRotation = switch (controller.value.deviceOrientation) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };
    final sensor = cameras[cameraIndex].sensorOrientation;
    final rotationDegrees =
        cameras[cameraIndex].lensDirection == CameraLensDirection.front
        ? (sensor + deviceRotation) % 360
        : (sensor - deviceRotation + 360) % 360;
    final rotation = InputImageRotationValue.fromRawValue(rotationDegrees);
    if (rotation == null) return null;

    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _processCameraFrame(CameraImage image) async {
    if (mode != 'live' ||
        processingFrame ||
        capturing ||
        !mounted ||
        eyeStatuses[_eyeName] == EyeScanStatus.completed) {
      return;
    }
    processingFrame = true;
    try {
      final input = _inputImageFromCameraImage(image);
      if (input == null) {
        _resetPosition(
          'Camera image format is not supported for eye detection. Try switching cameras.',
        );
        return;
      }
      final faces = await detector.processImage(input);
      if (!mounted || capturing) return;
      if (faces.isEmpty) {
        _resetPosition(
          AppStrings.tr(ref.read(languageProvider), 'no_eye_detected'),
        );
        return;
      }

      final face = faces.reduce(
        (a, b) => a.boundingBox.width > b.boundingBox.width ? a : b,
      );
      final eyeRegions = _eyeRegions(face);
      final hasLeft = eyeRegions.containsKey('Left Eye');
      final hasRight = eyeRegions.containsKey('Right Eye');
      if (leftLandmarkVisible != hasLeft || rightLandmarkVisible != hasRight) {
        setState(() {
          leftLandmarkVisible = hasLeft;
          rightLandmarkVisible = hasRight;
        });
      }
      if (!eyeRegions.containsKey(_eyeName)) {
        _resetPosition(
          AppStrings.tr(ref.read(languageProvider), 'selected_eye_missing'),
        );
        return;
      }
      final openProbability = eyeStep == 0
          ? face.leftEyeOpenProbability
          : face.rightEyeOpenProbability;
      if (openProbability != null && openProbability < 0.2) {
        _resetPosition('Keep the selected eye open and visible.');
        return;
      }
      if (detectionFailed) {
        setState(() => detectionFailed = false);
      }

      final rotated =
          input.metadata!.rotation == InputImageRotation.rotation90deg ||
          input.metadata!.rotation == InputImageRotation.rotation270deg;
      final frameWidth = (rotated ? image.height : image.width).toDouble();
      final frameHeight = (rotated ? image.width : image.height).toDouble();
      final bounds = face.boundingBox;
      final faceWidthRatio = bounds.width / frameWidth;
      final centerX = bounds.center.dx / frameWidth;
      final centerY = bounds.center.dy / frameHeight;
      final minFaceRatio = visionMode == 'Near' ? 0.18 : 0.10;
      final maxFaceRatio = visionMode == 'Near' ? 0.58 : 0.34;
      final targetFaceRatio = visionMode == 'Near' ? 0.38 : 0.22;

      if (faceWidthRatio < minFaceRatio) {
        _resetPosition(
          AppStrings.tr(ref.read(languageProvider), 'move_closer'),
        );
        return;
      }
      if (faceWidthRatio > maxFaceRatio) {
        _resetPosition(
          AppStrings.tr(ref.read(languageProvider), 'move_farther'),
        );
        return;
      }
      if (centerX < 0.20 ||
          centerX > 0.80 ||
          centerY < 0.15 ||
          centerY > 0.85) {
        _resetPosition(
          AppStrings.tr(ref.read(languageProvider), 'face_not_aligned'),
        );
        return;
      }

      final previous = lastFaceBounds;
      final stable =
          previous != null &&
          (previous.center.dx - bounds.center.dx).abs() / frameWidth < 0.025 &&
          (previous.center.dy - bounds.center.dy).abs() / frameHeight < 0.025 &&
          (previous.width - bounds.width).abs() / frameWidth < 0.025;
      lastFaceBounds = bounds;
      final now = DateTime.now();
      if (!stable || stableSince == null) {
        stableSince = now;
      }
      final elapsed = now.difference(stableSince!).inMilliseconds;
      final progress = (elapsed / 2200).clamp(0.0, 1.0);
      final fitProgress =
          (1 -
                  (faceWidthRatio - targetFaceRatio).abs() /
                      ((maxFaceRatio - minFaceRatio) / 2))
              .clamp(0.0, 1.0);
      if (mounted &&
          (instruction !=
                  AppStrings.tr(ref.read(languageProvider), 'hold_still') ||
              (progress - framingProgress).abs() >= 0.1 ||
              (fitProgress - faceFitProgress).abs() >= 0.1)) {
        setState(() {
          framingProgress = progress;
          faceFitProgress = fitProgress;
          instruction = AppStrings.tr(ref.read(languageProvider), 'hold_still');
        });
      }
      if (progress >= 1 && !capturing) {
        await _captureAndAnalyze();
      }
    } catch (error) {
      if (mounted) {
        _resetPosition('Eye detection failed. Please retry: $error');
      }
    } finally {
      processingFrame = false;
    }
  }

  void _resetPosition(String message) {
    stableSince = null;
    lastFaceBounds = null;
    final oldDetectionFailed = detectionFailed;
    detectionFailed =
        message.toLowerCase().contains('eye detected') ||
        message.toLowerCase().contains('detection failed');
    if (!mounted) return;
    if (instruction != message ||
        framingProgress != 0 ||
        faceFitProgress != 0 ||
        oldDetectionFailed != detectionFailed) {
      setState(() {
        instruction = message;
        framingProgress = 0;
        faceFitProgress = 0;
      });
    }
  }

  void _retryDetection() {
    stableSince = null;
    lastFaceBounds = null;
    setState(() {
      detectionFailed = false;
      framingProgress = 0;
      faceFitProgress = 0;
      instruction = 'Center your face and keep the selected eye visible.';
    });
  }

  Rect _eyeCrop(Face face, FaceLandmark eye) {
    final faceBounds = face.boundingBox;
    final width = faceBounds.width * 0.30;
    final height = faceBounds.height * 0.16;
    final center = Offset(eye.position.x.toDouble(), eye.position.y.toDouble());
    return Rect.fromCenter(
      center: center,
      width: width,
      height: height,
    ).intersect(faceBounds);
  }

  Future<String> _analyzeEyeFile(XFile file, String eyeName) async {
    final faces = await stillImageDetector.processImage(
      InputImage.fromFilePath(file.path),
    );
    if (faces.isEmpty) {
      throw StateError(
        AppStrings.tr(ref.read(languageProvider), 'upload_full_face'),
      );
    }
    final face = faces.reduce(
      (a, b) => a.boundingBox.width > b.boundingBox.width ? a : b,
    );
    final region = _eyeRegions(face)[eyeName];
    if (region == null) {
      throw StateError(
        AppStrings.tr(ref.read(languageProvider), 'selected_eye_missing'),
      );
    }
    return _analyzeDetectedEye(
      file: file,
      eyeName: eyeName,
      region: region,
      testType: mode == 'live' ? 'Live Eye Capture' : 'Uploaded Photo',
    );
  }

  Future<String> _analyzeDetectedEye({
    required XFile file,
    required String eyeName,
    required Rect region,
    required String testType,
    Map<String, dynamic>? quality,
  }) async {
    final imageQuality =
        quality ?? await AiBridge.evaluateImageQuality(file.path);
    if (imageQuality['isAcceptable'] != true) {
      final feedback = imageQuality['feedback']?.toString() ?? '';
      final key = switch (feedback) {
        'Image too blurry' => 'quality_blurry',
        'Lighting too dark' => 'quality_dark',
        'Glare detected' => 'quality_glare',
        _ => 'quality_insufficient',
      };
      throw StateError(AppStrings.tr(ref.read(languageProvider), key));
    }
    final analysis = await AiBridge.analyzeEyeImage(
      file.path,
      eyeBounds: region,
    );
    if (analysis['demoFallback'] == true) {
      throw StateError('AI model fallback is not permitted.');
    }
    final label = analysis['uiLabel']?.toString() ?? '';
    if (ScreeningClassifier.fromModelLabel(label) ==
        ScreeningClassification.unavailable) {
      throw StateError('The model returned an unsupported screening result.');
    }
    final score = analysis['rednessProbability'];
    await ref
        .read(scanHistoryProvider.notifier)
        .add(
          ScanRecord(
            id: createScanId(),
            dateTime: DateTime.now(),
            testType: testType,
            eye: eyeName,
            result: label,
            measurement: testType == 'Live Eye Capture'
                ? 'Approximate camera framing'
                : 'Model result from uploaded image',
            score: score is num ? score.toDouble() : null,
            status: 'completed',
          ),
          localImagePath: file.path,
        );
    return label;
  }

  Future<void> _analyzePairedUpload() async {
    final photo = pairedFacePhoto;
    if (photo == null || processingPairedUpload) return;
    setState(() {
      processingPairedUpload = true;
      eyeStatuses['Left Eye'] = EyeScanStatus.scanning;
      eyeStatuses['Right Eye'] = EyeScanStatus.scanning;
      eyeResults.clear();
      eyeErrors.clear();
    });
    try {
      final faces = await stillImageDetector.processImage(
        InputImage.fromFilePath(photo.path),
      );
      if (faces.isEmpty) {
        throw StateError(
          AppStrings.tr(ref.read(languageProvider), 'upload_full_face'),
        );
      }
      final face = faces.reduce(
        (a, b) => a.boundingBox.width > b.boundingBox.width ? a : b,
      );
      final regions = _eyeRegions(face);
      final quality = await AiBridge.evaluateImageQuality(photo.path);
      if (quality['isAcceptable'] != true) {
        final feedback = quality['feedback']?.toString() ?? '';
        final key = switch (feedback) {
          'Image too blurry' => 'quality_blurry',
          'Lighting too dark' => 'quality_dark',
          'Glare detected' => 'quality_glare',
          _ => 'quality_insufficient',
        };
        throw StateError(AppStrings.tr(ref.read(languageProvider), key));
      }

      for (final eyeName in const ['Left Eye', 'Right Eye']) {
        final region = regions[eyeName];
        if (region == null) {
          _setEyeStatus(
            eyeName,
            EyeScanStatus.failed,
            error: AppStrings.tr(
              ref.read(languageProvider),
              'eye_not_detected',
            ),
          );
          continue;
        }
        try {
          final result = await _analyzeDetectedEye(
            file: photo,
            eyeName: eyeName,
            region: region,
            testType: 'Uploaded Photo',
            quality: quality,
          );
          _setEyeStatus(eyeName, EyeScanStatus.completed, result: result);
          if (eyeName == 'Left Eye') leftPhoto = photo;
          if (eyeName == 'Right Eye') rightPhoto = photo;
        } catch (error) {
          _setEyeStatus(
            eyeName,
            EyeScanStatus.failed,
            error: error.toString().replaceAll('Bad state: ', ''),
          );
        }
      }
      final detected = regions.isNotEmpty;
      if (!detected && mounted) {
        _showMessage(
          AppStrings.tr(ref.read(languageProvider), 'no_eye_detected'),
        );
      }
    } catch (error) {
      for (final eyeName in const ['Left Eye', 'Right Eye']) {
        _setEyeStatus(
          eyeName,
          EyeScanStatus.failed,
          error: error.toString().replaceAll('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => processingPairedUpload = false);
    }
  }

  Future<void> _captureAndAnalyze() async {
    final controller = camera;
    if (capturing || controller == null || !controller.value.isInitialized) {
      return;
    }
    final scannedEye = _eyeName;
    capturing = true;
    stableSince = null;
    _setEyeStatus(scannedEye, EyeScanStatus.scanning);
    if (mounted) {
      setState(() {
        instruction = 'Capturing and validating the selected eye…';
        framingProgress = 0;
        faceFitProgress = 0;
      });
    }
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      final photo = await controller.takePicture();
      final label = await _analyzeEyeFile(photo, scannedEye);
      if (!mounted) return;
      if (scannedEye == 'Left Eye') {
        leftPhoto = photo;
      } else {
        rightPhoto = photo;
      }
      setState(() {
        eyeStatuses[scannedEye] = EyeScanStatus.completed;
        eyeResults[scannedEye] = label;
        eyeErrors.remove(scannedEye);
        if (scannedEye == 'Left Eye' &&
            eyeStatuses['Right Eye'] != EyeScanStatus.completed) {
          eyeStep = 1;
          eyeStatuses['Right Eye'] = EyeScanStatus.scanning;
          instruction = AppStrings.tr(
            ref.read(languageProvider),
            'scan_next_eye',
          );
        } else {
          instruction = AppStrings.tr(
            ref.read(languageProvider),
            'both_eyes_complete',
          );
        }
      });
    } catch (error) {
      if (mounted) {
        _setEyeStatus(
          scannedEye,
          EyeScanStatus.failed,
          error: error.toString().replaceAll('Bad state: ', ''),
        );
        setState(() {
          instruction = AppStrings.format(
            ref.read(languageProvider),
            'scan_not_saved',
            {'error': error.toString().replaceAll('Bad state: ', '')},
          );
          framingProgress = 0;
        });
      }
    } finally {
      capturing = false;
      if (mounted &&
          !finishRequested &&
          camera == controller &&
          controller.value.isInitialized &&
          !controller.value.isStreamingImages) {
        try {
          await controller.startImageStream(_processCameraFrame);
        } catch (error) {
          setState(
            () => cameraError = 'Could not restart camera preview: $error',
          );
        }
      }
    }
  }

  Future<void> _pick(bool isLeft) async {
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 95,
    );
    if (file != null && mounted) {
      setState(() {
        final eye = isLeft ? 'Left Eye' : 'Right Eye';
        if (isLeft) leftPhoto = file;
        if (!isLeft) rightPhoto = file;
        eyeStatuses[eye] = EyeScanStatus.notScanned;
        eyeResults.remove(eye);
        eyeErrors.remove(eye);
      });
    }
  }

  Future<void> _pickFullFacePhoto() async {
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 95,
    );
    if (file != null && mounted) {
      setState(() => pairedFacePhoto = file);
    }
  }

  void _rescanEye(String eyeName) {
    setState(() {
      eyeStep = eyeName == 'Left Eye' ? 0 : 1;
      eyeStatuses[eyeName] = EyeScanStatus.notScanned;
      eyeResults.remove(eyeName);
      eyeErrors.remove(eyeName);
      stableSince = null;
      lastFaceBounds = null;
      framingProgress = 0;
      faceFitProgress = 0;
    });
  }

  Future<void> _showResults() async {
    if (!eyeStatuses.values.contains(EyeScanStatus.completed)) return;
    try {
      finishRequested = true;
      final controller = camera;
      if (controller?.value.isStreamingImages ?? false) {
        await controller!.stopImageStream();
      }
      if (!mounted) return;
      context.pushReplacement(
        '/results',
        extra: {
          'left': eyeResults['Left Eye'] ?? 'Not Measured',
          'right': eyeResults['Right Eye'] ?? 'Not Measured',
          'resultType': 'eye-screening',
        },
      );
    } catch (error) {
      finishRequested = false;
      _showMessage('Could not open screening results: $error');
    }
  }

  String _statusLabel(EyeScanStatus status, String language) =>
      AppStrings.tr(language, switch (status) {
        EyeScanStatus.notScanned => 'scan_status_not_scanned',
        EyeScanStatus.scanning => 'scan_status_scanning',
        EyeScanStatus.completed => 'scan_status_completed',
        EyeScanStatus.failed => 'scan_status_failed',
      });

  Widget _eyeSessionCard(String eyeName, String language) {
    final status = eyeStatuses[eyeName] ?? EyeScanStatus.notScanned;
    final result = eyeResults[eyeName];
    final error = eyeErrors[eyeName];
    return OcuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.tr(
              language,
              eyeName == 'Left Eye' ? 'left_eye' : 'right_eye',
            ),
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          StatusChip(
            _statusLabel(status, language),
            color: status == EyeScanStatus.completed
                ? AppColors.pass
                : status == EyeScanStatus.failed
                ? AppColors.severe
                : AppColors.caption,
          ),
          if (result != null) ...[
            const SizedBox(height: 6),
            Text(
              AppStrings.tr(
                language,
                ScreeningClassifier.fromModelLabel(result) ==
                        ScreeningClassification.normal
                    ? 'normal'
                    : 'redness_detected',
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(
              error,
              style: const TextStyle(color: AppColors.severe, fontSize: 12),
            ),
          ],
          if (status == EyeScanStatus.completed ||
              status == EyeScanStatus.failed)
            TextButton(
              onPressed: () => _rescanEye(eyeName),
              child: Text(AppStrings.tr(language, 'scan_repeat_eye')),
            ),
        ],
      ),
    );
  }

  Future<void> _analyzeUploads() async {
    final selectedPhoto = eyeStep == 0 ? leftPhoto : rightPhoto;
    if (processingUpload || selectedPhoto == null) return;
    final scannedEye = _eyeName;
    setState(() => processingUpload = true);
    _setEyeStatus(scannedEye, EyeScanStatus.scanning);
    try {
      final label = await _analyzeEyeFile(selectedPhoto, scannedEye);
      if (scannedEye == 'Left Eye') {
        leftPhoto = selectedPhoto;
      } else {
        rightPhoto = selectedPhoto;
      }
      if (mounted) {
        setState(() {
          eyeStatuses[scannedEye] = EyeScanStatus.completed;
          eyeResults[scannedEye] = label;
          eyeErrors.remove(scannedEye);
          if (scannedEye == 'Left Eye' &&
              eyeStatuses['Right Eye'] != EyeScanStatus.completed) {
            eyeStep = 1;
            eyeStatuses['Right Eye'] = EyeScanStatus.scanning;
          }
        });
      }
    } catch (error) {
      _setEyeStatus(
        scannedEye,
        EyeScanStatus.failed,
        error: error.toString().replaceAll('Bad state: ', ''),
      );
      _showMessage(
        AppStrings.format(ref.read(languageProvider), 'scan_not_saved', {
          'error': error.toString().replaceAll('Bad state: ', ''),
        }),
      );
    } finally {
      if (mounted) setState(() => processingUpload = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final framingGuide = ref.watch(framingGuideProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.tr(language, 'eye_scanner')),
        actions: [
          IconButton(
            tooltip: AppStrings.tr(language, 'nearby_facilities'),
            onPressed: () => context.push('/location'),
            icon: const Icon(Icons.local_hospital_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'live',
                  label: Text(AppStrings.tr(language, 'live_eye_scan')),
                ),
                ButtonSegment(
                  value: 'upload',
                  label: Text(AppStrings.tr(language, 'upload_photo')),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (value) => setState(() => mode = value.first),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'Left Eye',
                  label: Text(AppStrings.tr(language, 'left_eye')),
                ),
                ButtonSegment(
                  value: 'Right Eye',
                  label: Text(AppStrings.tr(language, 'right_eye')),
                ),
              ],
              selected: {_eyeName},
              onSelectionChanged: (value) {
                if (capturing || processingUpload || processingPairedUpload) {
                  return;
                }
                setState(() {
                  eyeStep = value.first == 'Left Eye' ? 0 : 1;
                  stableSince = null;
                  lastFaceBounds = null;
                  framingProgress = 0;
                  faceFitProgress = 0;
                  leftLandmarkVisible = false;
                  rightLandmarkVisible = false;
                  if (eyeStatuses[_eyeName] != EyeScanStatus.completed) {
                    eyeStatuses[_eyeName] = EyeScanStatus.scanning;
                  }
                });
              },
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.tr(language, 'single_eye_scan'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.caption, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.tr(language, 'anatomical_eye_note'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.caption, fontSize: 12),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final leftCard = _eyeSessionCard('Left Eye', language);
                final rightCard = _eyeSessionCard('Right Eye', language);
                if (constraints.maxWidth < 380) {
                  return Column(
                    children: [leftCard, const SizedBox(height: 8), rightCard],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: leftCard),
                    const SizedBox(width: 8),
                    Expanded(child: rightCard),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            if (mode == 'live')
              _liveView(framingGuide, language)
            else
              _uploadView(language),
            if (eyeStatuses.values.contains(EyeScanStatus.completed)) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _showResults,
                  icon: const Icon(Icons.assessment_outlined),
                  label: Text(AppStrings.tr(language, 'scan_view_results')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _liveView(bool framingGuide, String language) {
    final controller = camera;
    final left = eyeStep == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle(
                '${left ? AppStrings.tr(language, 'left_eye') : AppStrings.tr(language, 'right_eye')} • ${eyeStep + 1}/2',
              ),
              const SizedBox(height: 8),
              Text(AppStrings.tr(language, 'scanner_instructions')),
              const SizedBox(height: 8),
              Text(
                AppStrings.tr(language, 'auto_scan'),
                style: const TextStyle(
                  color: AppColors.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(
              value: 'Near',
              label: Text(AppStrings.tr(language, 'near_vision')),
            ),
            ButtonSegment(
              value: 'Far',
              label: Text(AppStrings.tr(language, 'far_vision')),
            ),
          ],
          selected: {visionMode},
          onSelectionChanged: (value) {
            setState(() {
              visionMode = value.first;
              stableSince = null;
              framingProgress = 0;
            });
          },
        ),
        const SizedBox(height: 12),
        AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (controller?.value.isInitialized ?? false)
                  CameraPreview(controller!)
                else
                  Container(
                    color: AppColors.navy,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      cameraError ?? AppStrings.tr(language, 'starting_camera'),
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (framingGuide)
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 220,
                        height: 280,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: framingProgress >= 1
                                ? AppColors.pass
                                : Colors.white,
                            width: 3,
                          ),
                          borderRadius: BorderRadius.circular(110),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: AppStrings.tr(language, 'camera_switch'),
                      onPressed: switchingCamera || capturing
                          ? null
                          : _switchCamera,
                      icon: const Icon(Icons.cameraswitch, color: Colors.white),
                    ),
                  ),
                ),
                if (cameras.length < 2 && controller != null)
                  Positioned(
                    top: 56,
                    right: 12,
                    child: Text(
                      AppStrings.tr(language, 'single_camera'),
                      style: TextStyle(
                        color: Colors.white,
                        backgroundColor: Colors.black54,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (maximumZoom - minimumZoom > 0.05) ...[
          Row(
            children: [
              Text(AppStrings.tr(language, 'camera_zoom')),
              Expanded(
                child: Slider(
                  min: minimumZoom,
                  max: maximumZoom,
                  value: currentZoom.clamp(minimumZoom, maximumZoom).toDouble(),
                  divisions: ((maximumZoom - minimumZoom) * 2)
                      .round()
                      .clamp(1, 12)
                      .toInt(),
                  label: '${currentZoom.toStringAsFixed(1)}x',
                  onChanged: (value) => setState(() => currentZoom = value),
                  onChangeEnd: _setZoom,
                ),
              ),
              Text('${currentZoom.toStringAsFixed(1)}x'),
            ],
          ),
          Text(
            AppStrings.tr(language, 'digital_zoom_note'),
            style: const TextStyle(color: AppColors.caption, fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _landmarkStatus(
                AppStrings.tr(language, 'left_eye'),
                leftLandmarkVisible,
                language,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _landmarkStatus(
                AppStrings.tr(language, 'right_eye'),
                rightLandmarkVisible,
                language,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                instruction,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: faceFitProgress,
                minHeight: 8,
                color: AppColors.sky,
                backgroundColor: AppColors.divider,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 4),
              Text(
                AppStrings.tr(language, 'approx_face_fit'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.caption, fontSize: 12),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: framingProgress,
                minHeight: 8,
                color: framingProgress >= 1
                    ? AppColors.pass
                    : AppColors.royalBlue,
                backgroundColor: AppColors.divider,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 6),
              Text(
                AppStrings.tr(language, 'position_stability'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.caption, fontSize: 12),
              ),
              if (detectionFailed)
                TextButton.icon(
                  onPressed: _retryDetection,
                  icon: const Icon(Icons.refresh),
                  label: Text(AppStrings.tr(language, 'retry_eye_detection')),
                ),
              if (cameraError != null) ...[
                const SizedBox(height: 8),
                Text(
                  cameraError!,
                  style: const TextStyle(color: AppColors.severe),
                  textAlign: TextAlign.center,
                ),
                TextButton.icon(
                  onPressed: switchingCamera ? null : _initializeCamera,
                  icon: const Icon(Icons.refresh),
                  label: Text(AppStrings.tr(language, 'retry_camera')),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _landmarkStatus(String eye, bool visible, String language) {
    return Row(
      children: [
        Icon(
          visible ? Icons.check_circle : Icons.visibility_off,
          size: 18,
          color: visible ? AppColors.pass : AppColors.caption,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            '$eye: ${AppStrings.tr(language, visible ? 'eye_landmark_detected' : 'eye_landmark_missing')}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _uploadView(String language) {
    final selectedPhoto = eyeStep == 0 ? leftPhoto : rightPhoto;
    return Column(
      children: [
        _uploadCard(_eyeName, selectedPhoto, eyeStep == 0),
        const SizedBox(height: 10),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(AppStrings.tr(language, 'paired_photo_preview')),
              const SizedBox(height: 6),
              Text(AppStrings.tr(language, 'upload_face_photo_description')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: processingPairedUpload ? null : _pickFullFacePhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(AppStrings.tr(language, 'upload_face_photo')),
              ),
              if (pairedFacePhoto != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 190,
                  child: Image.file(
                    File(pairedFacePhoto!.path),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, error) => Center(
                      child: Text(
                        AppStrings.format(
                          language,
                          'image_preview_unavailable',
                          {'error': error.toString()},
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: processingPairedUpload
                      ? null
                      : _analyzePairedUpload,
                  icon: processingPairedUpload
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.visibility_outlined),
                  label: Text(AppStrings.tr(language, 'analyze_both_eyes')),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle(AppStrings.tr(language, 'photo_guidelines')),
              SizedBox(height: 8),
              Text(AppStrings.tr(language, 'bright_even_light')),
              Text(AppStrings.tr(language, 'keep_eye_visible')),
              Text(AppStrings.tr(language, 'upload_full_face')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: selectedPhoto != null && !processingUpload
                ? _analyzeUploads
                : null,
            child: processingUpload
                ? const CircularProgressIndicator()
                : Text(AppStrings.tr(language, 'analyze_selected_eye')),
          ),
        ),
      ],
    );
  }

  Widget _uploadCard(String label, XFile? file, bool isLeft) {
    final language = ref.watch(languageProvider);
    return InkWell(
      onTap: () => _pick(isLeft),
      child: Container(
        height: 130,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.royalBlue.withValues(alpha: .45),
            width: 2,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
        child: file == null
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.add_photo_alternate_outlined,
                    color: AppColors.royalBlue,
                    size: 38,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.format(language, 'select_eye_photo', {
                      'eye': label,
                    }),
                    style: const TextStyle(
                      color: AppColors.royalBlue,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(
                      File(file.path),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, error) => Center(
                        child: Text(
                          AppStrings.format(
                            ref.read(languageProvider),
                            'image_preview_unavailable',
                            {'error': '$error'},
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    alignment: Alignment.bottomLeft,
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black54],
                      ),
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
