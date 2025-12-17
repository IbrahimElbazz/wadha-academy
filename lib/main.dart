import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:screen_protector/screen_protector.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';
import 'dart:io';

// wad7a
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Wadha Academy',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const WebViewScreen(),
    );
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _webViewController;
  double _loadingProgress = 0.0;
  bool _isLoading = true;
  String? _errorMessage;
  bool _hasLoadedSuccessfully = false;
  final String _initialUrl = 'http://wadhaacademy.anmka.com/';

  @override
  void initState() {
    super.initState();
    _initializeWebViewController();
    _initializeScreenProtector();
  }

  void _initializeWebViewController() {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 10; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      )
      ..enableZoom(true)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'FlutterFilePicker',
        onMessageReceived: (JavaScriptMessage message) {
          _handleFilePickerMessage(message.message);
        },
      )
      ..addJavaScriptChannel(
        'FlutterImagePicker',
        onMessageReceived: (JavaScriptMessage message) {
          _handleImagePickerMessage(message.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            debugPrint('🚀 Page started loading: $url');
            debugPrint('📋 Request headers: X-App-Source: anmka');
            if (mounted) {
              setState(() {
                _loadingProgress = 0.0;
                _isLoading = true;
                _errorMessage = null;
              });
            }
          },
          onPageFinished: (url) {
            debugPrint('✅ Page finished loading: $url');
            if (mounted) {
              setState(() {
                _loadingProgress = 1.0;
                _isLoading = false;
                _hasLoadedSuccessfully = true;
                _errorMessage = null;
              });
            }
            // Inject JavaScript helper functions
            _injectJavaScriptHelpers();
          },
          onWebResourceError: (error) {
            debugPrint('❌ WebView Error: ${error.description}');
            if (!_hasLoadedSuccessfully) {
              if (mounted) {
                setState(() {
                  _errorMessage = 'خطأ في تحميل الصفحة: ${error.description}';
                  _isLoading = false;
                });
              }
            }
          },
          onNavigationRequest: (request) async {
            final url = request.url;
            debugPrint('🧭 Navigation request: $url');

            // Handle Android Intent URLs specially
            if (url.startsWith('intent://')) {
              try {
                // Parse the intent URL to extract the actual scheme and package
                // Format: intent://...#Intent;scheme=SCHEME;package=PACKAGE;end
                final intentMatch = RegExp(
                  r'intent://(.+)#Intent;scheme=([^;]+);package=([^;]+);end',
                ).firstMatch(url);

                if (intentMatch != null) {
                  final scheme = intentMatch.group(2);
                  final packageName = intentMatch.group(3);
                  final path = intentMatch.group(1);

                  // Try the app-specific scheme first (e.g., fb-messenger://)
                  final appUrl = '$scheme://$path';
                  debugPrint('🔄 Trying app URL: $appUrl');

                  try {
                    final uri = Uri.parse(appUrl);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      debugPrint('✅ Opened with app scheme: $appUrl');
                      return NavigationDecision.prevent;
                    }
                  } catch (e) {
                    debugPrint('⚠️ App scheme failed, trying package: $e');
                  }

                  // If app scheme fails, try opening the package directly
                  final marketUrl = 'market://details?id=$packageName';
                  try {
                    final uri = Uri.parse(marketUrl);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      debugPrint('✅ Opened Play Store for: $packageName');
                    }
                  } catch (e) {
                    debugPrint('❌ Could not open app or Play Store: $e');
                  }
                }
              } catch (e) {
                debugPrint('❌ Error parsing intent URL: $e');
              }
              return NavigationDecision.prevent;
            }

            // Allow YouTube URLs to load in WebView
            if (url.contains('youtube.com') ||
                url.contains('youtu.be') ||
                url.contains('googlevideo.com') ||
                url.contains('ytimg.com')) {
              debugPrint('📺 Allowing YouTube URL: $url');
              return NavigationDecision.navigate;
            }

            // Check if it's an external URL scheme (WhatsApp, tel, mailto, etc.)
            if (url.startsWith('whatsapp://') ||
                url.startsWith('tel:') ||
                url.startsWith('mailto:') ||
                url.startsWith('sms:') ||
                url.startsWith('fb://') ||
                url.startsWith('fb-messenger://') ||
                url.startsWith('instagram://') ||
                url.startsWith('twitter://') ||
                url.startsWith('tg://')) {
              // Try to launch the external app
              try {
                final uri = Uri.parse(url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                  debugPrint('✅ Opened external app: $url');
                } else {
                  debugPrint('❌ Cannot launch: $url');
                }
              } catch (e) {
                debugPrint('❌ Error launching URL: $e');
              }
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(
        Uri.parse(_initialUrl),
        headers: {
          'X-App-Source': 'anmka', // <-- الهيدر اللي بيتأكد منه السيرفر
        },
      );

    // Configure Android-specific settings for video playback
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidController =
          _webViewController.platform as AndroidWebViewController;
      androidController.setMediaPlaybackRequiresUserGesture(false);
    }

    // Print header when app opens
    debugPrint('🔧 WebView initialized');
    debugPrint('📋 Headers being sent: X-App-Source: anmka');
    debugPrint('🌐 Loading URL: $_initialUrl');
    debugPrint('🎥 Video playback enabled: true');
  }

  /// Initialize screen protection on Android/iOS
  Future<void> _initializeScreenProtector() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        debugPrint('🛡️ Enabling Android screen protection...');
        await ScreenProtector.protectDataLeakageOn();
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        debugPrint('🛡️ Enabling iOS screenshot prevention...');
        await ScreenProtector.preventScreenshotOn();
      }
    } catch (e) {
      debugPrint('❌ ScreenProtector init error: $e');
    }
  }

  void _refreshWebView() {
    debugPrint('🔄 Refreshing WebView...');
    if (mounted) {
      setState(() {
        _loadingProgress = 0.0;
        _isLoading = true;
        _errorMessage = null;
        _hasLoadedSuccessfully = false;
      });
    }
    _webViewController.reload();
  }

  /// Handle file picker requests from JavaScript
  Future<void> _handleFilePickerMessage(String message) async {
    try {
      debugPrint('📁 File picker request: $message');

      // Request storage permission
      bool hasPermission = await _requestStoragePermission();
      if (!hasPermission) {
        _sendFilePickerResult(null, 'تم رفض الصلاحية');
        return;
      }

      // Open file picker
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final file = File(result.files.single.path!);
        final bytes = await file.readAsBytes();
        final base64String = base64Encode(bytes);
        final fileName = result.files.single.name;
        final fileSize = file.lengthSync();
        final mimeType =
            result.files.single.extension ?? 'application/octet-stream';

        _sendFilePickerResult({
          'name': fileName,
          'size': fileSize,
          'type': mimeType,
          'base64': base64String,
          'path': result.files.single.path,
        }, null);
      } else {
        _sendFilePickerResult(null, 'لم يتم اختيار ملف');
      }
    } catch (e) {
      debugPrint('❌ File picker error: $e');
      _sendFilePickerResult(null, 'خطأ في اختيار الملف: $e');
    }
  }

  /// Handle image picker requests from JavaScript
  Future<void> _handleImagePickerMessage(String message) async {
    try {
      debugPrint('📷 Image picker request: $message');

      // Parse the message to determine source (camera or gallery)
      final Map<String, dynamic>? params = message.isNotEmpty
          ? jsonDecode(message) as Map<String, dynamic>?
          : null;

      final String source =
          params?['source'] ?? 'gallery'; // 'camera' or 'gallery'

      // Request permissions
      bool hasPermission = await _requestImagePermission(source == 'camera');
      if (!hasPermission) {
        _sendImagePickerResult(null, 'تم رفض الصلاحية');
        return;
      }

      // Open image picker
      final ImagePicker picker = ImagePicker();
      XFile? image;

      if (source == 'camera') {
        image = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
        );
      } else {
        image = await picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
        );
      }

      if (image != null) {
        final file = File(image.path);
        final bytes = await file.readAsBytes();
        final base64String = base64Encode(bytes);
        final fileName = image.name;
        final fileSize = file.lengthSync();

        _sendImagePickerResult({
          'name': fileName,
          'size': fileSize,
          'type': 'image/${image.path.split('.').last}',
          'base64': base64String,
          'path': image.path,
        }, null);
      } else {
        _sendImagePickerResult(null, 'لم يتم اختيار صورة');
      }
    } catch (e) {
      debugPrint('❌ Image picker error: $e');
      _sendImagePickerResult(null, 'خطأ في اختيار الصورة: $e');
    }
  }

  /// Request storage permission
  Future<bool> _requestStoragePermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // For Android 13+ (API 33+), use READ_MEDIA_IMAGES
      if (Platform.isAndroid) {
        final androidInfo = await Permission.storage.status;
        if (androidInfo.isDenied) {
          final result = await Permission.storage.request();
          if (result.isGranted) return true;
        } else if (androidInfo.isGranted) {
          return true;
        }

        // Try READ_MEDIA_IMAGES for Android 13+
        final mediaImages = await Permission.photos.status;
        if (mediaImages.isDenied) {
          final result = await Permission.photos.request();
          if (result.isGranted) return true;
        } else if (mediaImages.isGranted) {
          return true;
        }

        // Try READ_MEDIA_VIDEO
        final mediaVideo = await Permission.videos.status;
        if (mediaVideo.isDenied) {
          final result = await Permission.videos.request();
          if (result.isGranted) return true;
        } else if (mediaVideo.isGranted) {
          return true;
        }
      }
    }
    return true; // iOS doesn't need explicit permission for file picker
  }

  /// Request image/camera permission
  Future<bool> _requestImagePermission(bool isCamera) async {
    if (isCamera) {
      final cameraStatus = await Permission.camera.status;
      if (cameraStatus.isDenied) {
        final result = await Permission.camera.request();
        return result.isGranted;
      }
      return cameraStatus.isGranted;
    } else {
      return await _requestStoragePermission();
    }
  }

  /// Send file picker result back to JavaScript
  void _sendFilePickerResult(Map<String, dynamic>? fileData, String? error) {
    final result = {
      'success': fileData != null,
      'data': fileData,
      'error': error,
    };
    final jsonResult = jsonEncode(result);
    _webViewController.runJavaScript('''
      if (window.onFlutterFilePickerResult) {
        window.onFlutterFilePickerResult($jsonResult);
      }
    ''');
  }

  /// Send image picker result back to JavaScript
  void _sendImagePickerResult(Map<String, dynamic>? imageData, String? error) {
    final result = {
      'success': imageData != null,
      'data': imageData,
      'error': error,
    };
    final jsonResult = jsonEncode(result);
    _webViewController.runJavaScript('''
      if (window.onFlutterImagePickerResult) {
        window.onFlutterImagePickerResult($jsonResult);
      }
    ''');
  }

  /// Inject JavaScript helper functions into the web page
  void _injectJavaScriptHelpers() {
    _webViewController.runJavaScript('''
      (function() {
        // Check if already injected
        if (window.flutterFilePickerInjected) {
          return;
        }
        window.flutterFilePickerInjected = true;

        // Helper function to pick an image
        window.pickImage = function(source) {
          return new Promise(function(resolve, reject) {
            if (typeof FlutterImagePicker === 'undefined') {
              reject(new Error('FlutterImagePicker غير متاح'));
              return;
            }
            
            window.onFlutterImagePickerResult = function(result) {
              delete window.onFlutterImagePickerResult;
              if (result.success) {
                resolve(result.data);
              } else {
                reject(new Error(result.error || 'فشل اختيار الصورة'));
              }
            };
            
            const message = JSON.stringify({ source: source || 'gallery' });
            FlutterImagePicker.postMessage(message);
          });
        };

        // Helper function to pick a file
        window.pickFile = function() {
          return new Promise(function(resolve, reject) {
            if (typeof FlutterFilePicker === 'undefined') {
              reject(new Error('FlutterFilePicker غير متاح'));
              return;
            }
            
            window.onFlutterFilePickerResult = function(result) {
              delete window.onFlutterFilePickerResult;
              if (result.success) {
                resolve(result.data);
              } else {
                reject(new Error(result.error || 'فشل اختيار الملف'));
              }
            };
            
            FlutterFilePicker.postMessage('');
          });
        };

        // Function to setup file input handlers
        function setupFileInputs() {
          const fileInputs = document.querySelectorAll('input[type="file"]:not([data-flutter-handled])');
          fileInputs.forEach(function(input) {
            input.setAttribute('data-flutter-handled', 'true');
            
            input.addEventListener('click', function(e) {
              e.preventDefault();
              e.stopPropagation();
              
              const accept = input.getAttribute('accept') || '';
              const isImage = accept.includes('image') || accept === '';
              
              if (isImage) {
                // Check if it's camera or gallery based on input attributes
                const source = input.hasAttribute('capture') ? 'camera' : 'gallery';
                
                window.pickImage(source).then(function(imageData) {
                  // Create a File object from base64
                  const byteCharacters = atob(imageData.base64);
                  const byteNumbers = new Array(byteCharacters.length);
                  for (let i = 0; i < byteCharacters.length; i++) {
                    byteNumbers[i] = byteCharacters.charCodeAt(i);
                  }
                  const byteArray = new Uint8Array(byteNumbers);
                  const blob = new Blob([byteArray], { type: imageData.type });
                  const file = new File([blob], imageData.name, { type: imageData.type });
                  
                  // Create a DataTransfer object to set files
                  const dataTransfer = new DataTransfer();
                  dataTransfer.items.add(file);
                  input.files = dataTransfer.files;
                  
                  // Trigger change event
                  const event = new Event('change', { bubbles: true });
                  input.dispatchEvent(event);
                }).catch(function(error) {
                  console.error('Error picking image:', error);
                  alert('خطأ في اختيار الصورة: ' + error.message);
                });
              } else {
                // Pick any file
                window.pickFile().then(function(fileData) {
                  const byteCharacters = atob(fileData.base64);
                  const byteNumbers = new Array(byteCharacters.length);
                  for (let i = 0; i < byteCharacters.length; i++) {
                    byteNumbers[i] = byteCharacters.charCodeAt(i);
                  }
                  const byteArray = new Uint8Array(byteNumbers);
                  const blob = new Blob([byteArray], { type: fileData.type });
                  const file = new File([blob], fileData.name, { type: fileData.type });
                  
                  const dataTransfer = new DataTransfer();
                  dataTransfer.items.add(file);
                  input.files = dataTransfer.files;
                  
                  const event = new Event('change', { bubbles: true });
                  input.dispatchEvent(event);
                }).catch(function(error) {
                  console.error('Error picking file:', error);
                  alert('خطأ في اختيار الملف: ' + error.message);
                });
              }
            });
          });
        }

        // Setup file inputs when DOM is ready
        if (document.readyState === 'loading') {
          document.addEventListener('DOMContentLoaded', setupFileInputs);
        } else {
          setupFileInputs();
        }

        // Use MutationObserver to watch for dynamically added file inputs
        const observer = new MutationObserver(function(mutations) {
          setupFileInputs();
        });

        observer.observe(document.body, {
          childList: true,
          subtree: true
        });

        // Also setup on page navigation (for SPA)
        let lastUrl = location.href;
        new MutationObserver(function() {
          const url = location.href;
          if (url !== lastUrl) {
            lastUrl = url;
            setTimeout(setupFileInputs, 500);
          }
        }).observe(document, { subtree: true, childList: true });
      })();
    ''');
  }

  @override
  void dispose() {
    // Disable screen protection when leaving
    if (defaultTargetPlatform == TargetPlatform.android) {
      ScreenProtector.protectDataLeakageOff();
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      ScreenProtector.preventScreenshotOff();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            _refreshWebView();
          },
          child: Stack(
            children: [
              WebViewWidget(controller: _webViewController),
              if (_isLoading && _loadingProgress < 1.0)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _loadingProgress,
                    backgroundColor: Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Colors.blue[700]!,
                    ),
                    minHeight: 3,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
