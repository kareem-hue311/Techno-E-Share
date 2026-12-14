import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const TechnoShareApp());
}

class TechnoShareApp extends StatelessWidget {
  const TechnoShareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Techno-Share',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          secondary: Color(0xFF0284C7),
        ),
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: ShareServerScreen(),
      ),
    );
  }
}

class ShareServerScreen extends StatefulWidget {
  const ShareServerScreen({super.key});

  @override
  State<ShareServerScreen> createState() => _ShareServerScreenState();
}

class _ShareServerScreenState extends State<ShareServerScreen> {
  final TextEditingController _ssidController = TextEditingController(text: 'Techno-E');
  final TextEditingController _passController = TextEditingController(text: '80000000');

  HttpServer? _server;
  String? _serverUrl;
  List<String> _allLocalUrls = [];
  String? _filePath;
  bool _isRunning = false;

  @override
  void initState() {
    super.initState();
    _loadSavedSettings();
  }

  Future<void> _loadSavedSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _ssidController.text = prefs.getString('ssid') ?? 'Techno-E';
      _passController.text = prefs.getString('pass') ?? '80000000';
      final savedPath = prefs.getString('file_path');
      if (savedPath != null && File(savedPath).existsSync()) {
        _filePath = savedPath;
      }
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ssid', _ssidController.text.trim());
    await prefs.setString('pass', _passController.text.trim());
    if (_filePath != null) {
      await prefs.setString('file_path', _filePath!);
    }
  }

  Future<void> _pickAnyFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.any,
    );
    if (result != null && result.files.single.path != null) {
      setState(() {
        _filePath = result.files.single.path!;
      });
      await _saveSettings();
    }
  }

  bool _isPrivateIp(String ip) {
    return ip.startsWith('192.168.') ||
        ip.startsWith('10.') ||
        ip.startsWith('172.');
  }

  // جلب جميع عناوين IP المحلية للجهاز مع إعطاء الأولوية لواجهة الهوت سبوت (swlan / ap / wlan)
  Future<List<String>> _getDeviceLocalIps() async {
    List<String> priorityIps = [];
    List<String> otherIps = [];

    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );

      for (var interface in interfaces) {
        final name = interface.name.toLowerCase();
        for (var addr in interface.addresses) {
          final ip = addr.address;
          if (_isPrivateIp(ip)) {
            if (name.contains('swlan') || name.contains('ap') || name.contains('wlan')) {
              priorityIps.add(ip);
            } else {
              otherIps.add(ip);
            }
          }
        }
      }
    } catch (_) {}

    final combined = [...priorityIps, ...otherIps];
    if (combined.isEmpty) {
      combined.add('192.168.43.1');
    }
    return combined.toSet().toList();
  }

  Future<void> _toggleServer() async {
    if (_isRunning) {
      await _server?.close(force: true);
      setState(() {
        _isRunning = false;
        _serverUrl = null;
        _allLocalUrls = [];
      });
      return;
    }

    await _saveSettings();

    final fileName = _filePath != null ? _filePath!.split('/').last : 'app.apk';

    var handler = const Pipeline().addHandler((Request request) async {
      if (request.url.path == 'download' && _filePath != null) {
        final file = File(_filePath!);
        if (await file.exists()) {
          final length = await file.length();
          final isApk = fileName.toLowerCase().endsWith('.apk');
          return Response.ok(
            file.openRead(),
            headers: {
              'Content-Type': isApk
                  ? 'application/vnd.android.package-archive'
                  : 'application/octet-stream',
              'Content-Disposition': 'attachment; filename="$fileName"',
              'Content-Length': length.toString(),
            },
          );
        }
      }

      final downloadSection = _filePath != null
          ? '<a href="/download" class="btn">⬇️ تحميل ($fileName)</a>'
          : '<p class="warn">لم يتم تحديد ملف بعد من قبل المدير</p>';

      return Response.ok(
        '''
        <!DOCTYPE html>
        <html dir="rtl" lang="ar">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>Techno-E | مركز التحميل المحلي</title>
          <style>
            body { font-family: Tahoma, Arial, sans-serif; background: #0f172a; color: #f8fafc; text-align: center; padding: 40px 20px; margin: 0; }
            .card { background: #1e293b; border: 1px solid #334155; border-radius: 20px; padding: 32px 24px; max-width: 420px; margin: 20px auto; box-shadow: 0 12px 30px rgba(0,0,0,0.5); }
            h1 { color: #38bdf8; margin: 0 0 12px; font-size: 28px; }
            p { color: #cbd5e1; line-height: 1.7; font-size: 16px; }
            .btn { display: inline-block; background: linear-gradient(135deg, #0284c7, #38bdf8); color: #fff; text-decoration: none; padding: 16px 24px; border-radius: 12px; font-weight: bold; margin-top: 24px; font-size: 17px; word-break: break-all; box-shadow: 0 4px 15px rgba(56, 189, 248, 0.4); }
            .warn { color: #fbbf24; font-weight: bold; }
          </style>
        </head>
        <body>
          <div class="card">
            <h1>Techno-E</h1>
            <p>أهلاً بك في مركز تكنو.<br>تم الاتصال بالشبكة المحلية بنجاح بدون إنترنت.</p>
            $downloadSection
          </div>
        </body>
        </html>
        ''',
        headers: {'Content-Type': 'text/html; charset=utf-8'},
      );
    });

    _server = await io.serve(handler, InternetAddress.anyIPv4, 8080);
    final ips = await _getDeviceLocalIps();
    final urls = ips.map((ip) => 'http://$ip:${_server!.port}').toList();

    setState(() {
      _isRunning = true;
      _allLocalUrls = urls;
      _serverUrl = urls.first;
    });
  }

  @override
  void dispose() {
    _server?.close(force: true);
    _ssidController.dispose();
    _passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wifiQrData = 'WIFI:T:WPA;S:${_ssidController.text};P:${_passController.text};;';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Techno-Share | سيرفر المشاركة'),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E293B),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. فعّل نقطة الاتصال (Hotspot) في هاتفك أولاً، ثم اضغط بدء البث:',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF38BDF8)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ssidController,
                    decoration: const InputDecoration(
                      labelText: 'اسم نقطة الاتصال (SSID)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passController,
                    decoration: const InputDecoration(
                      labelText: 'كلمة السر',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: const Color(0xFF1E293B),
                foregroundColor: Colors.white,
              ),
              onPressed: _pickAnyFile,
              icon: const Icon(Icons.folder_open, color: Colors.greenAccent),
              label: Text(
                _filePath == null
                    ? '2. اختر أي تطبيق (APK) أو ملف للمشاركة'
                    : 'الملف المحدد: ${_filePath!.split('/').last}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isRunning ? Colors.redAccent : const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: _toggleServer,
              icon: Icon(_isRunning ? Icons.stop_circle : Icons.wifi_tethering),
              label: Text(
                _isRunning ? 'إيقاف البث المحلي' : '3. بدء البث وتوليد الأكواد',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            if (_isRunning && _serverUrl != null) ...[
              const SizedBox(height: 24),
              _buildQrCard(
                step: 'الخطوة الأولى للزبون',
                title: 'يمسح الكود للاتصال بالشبكة تلقائياً',
                data: wifiQrData,
              ),
              const SizedBox(height: 16),
              _buildQrCard(
                step: 'الخطوة الثانية للزبون',
                title: 'يمسح الكود لفتح صفحة التحميل فوراً',
                data: _serverUrl!,
                footer: _serverUrl!,
              ),
              if (_allLocalUrls.length > 1) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'روابط الشبكة البديلة (اضغط للتبديل إذا لزم):',
                        style: TextStyle(fontSize: 13, color: Colors.white70),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: _allLocalUrls.map((url) {
                          return ChoiceChip(
                            label: Text(url),
                            selected: _serverUrl == url,
                            onSelected: (_) => setState(() => _serverUrl = url),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQrCard({
    required String step,
    required String title,
    required String data,
    String? footer,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.4)),
      ),
      child: Column(
        children: [
          Text(step, style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(
              data: data,
              version: QrVersions.auto,
              size: 190.0,
            ),
          ),
          if (footer != null) ...[
            const SizedBox(height: 10),
            SelectableText(
              footer,
              style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
            ),
          ],
        ],
      ),
    );
  }
}
