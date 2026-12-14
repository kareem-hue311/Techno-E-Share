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
  String? _apkFilePath;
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
      final savedPath = prefs.getString('apk_path');
      if (savedPath != null && File(savedPath).existsSync()) {
        _apkFilePath = savedPath;
      }
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ssid', _ssidController.text.trim());
    await prefs.setString('pass', _passController.text.trim());
    if (_apkFilePath != null) {
      await prefs.setString('apk_path', _apkFilePath!);
    }
  }

  Future<void> _pickApkFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk'],
    );
    if (result != null && result.files.single.path != null) {
      setState(() {
        _apkFilePath = result.files.single.path!;
      });
      await _saveSettings();
    }
  }

  Future<String> _getHotspotIp() async {
    try {
      for (var interface in await NetworkInterface.list()) {
        if (interface.name.contains('ap') ||
            interface.name.contains('wlan') ||
            interface.name.contains('swlan')) {
          for (var addr in interface.addresses) {
            if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
              return addr.address;
            }
          }
        }
      }
    } catch (_) {}
    return '192.168.43.1';
  }

  Future<void> _toggleServer() async {
    if (_isRunning) {
      await _server?.close(force: true);
      setState(() {
        _isRunning = false;
        _serverUrl = null;
      });
      return;
    }

    await _saveSettings();

    var handler = const Pipeline().addHandler((Request request) async {
      if (request.url.path == 'download.apk' && _apkFilePath != null) {
        final file = File(_apkFilePath!);
        if (await file.exists()) {
          final length = await file.length();
          return Response.ok(
            file.openRead(),
            headers: {
              'Content-Type': 'application/vnd.android.package-archive',
              'Content-Disposition': 'attachment; filename="Techno-Fix.apk"',
              'Content-Length': length.toString(),
            },
          );
        }
      }

      final downloadSection = _apkFilePath != null
          ? '<a href="/download.apk" class="btn">⬇️ تحميل التطبيق الآن</a>'
          : '<p class="warn">لم يتم تحديد ملف APK بعد من قبل المدير</p>';

      return Response.ok(
        '''
        <!DOCTYPE html>
        <html dir="rtl" lang="ar">
        <head>
          <meta charset="UTF-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>Techno-E | تحميل التطبيق</title>
          <style>
            body { font-family: Tahoma, Arial, sans-serif; background: #0f172a; color: #f8fafc; text-align: center; padding: 40px 20px; margin: 0; }
            .card { background: #1e293b; border: 1px solid #334155; border-radius: 20px; padding: 32px 24px; max-width: 420px; margin: 20px auto; box-shadow: 0 12px 30px rgba(0,0,0,0.5); }
            h1 { color: #38bdf8; margin: 0 0 12px; font-size: 28px; }
            p { color: #cbd5e1; line-height: 1.7; font-size: 16px; }
            .btn { display: inline-block; background: linear-gradient(135deg, #0284c7, #38bdf8); color: #fff; text-decoration: none; padding: 16px 28px; border-radius: 12px; font-weight: bold; margin-top: 24px; font-size: 18px; box-shadow: 0 4px 15px rgba(56, 189, 248, 0.4); }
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
    final ip = await _getHotspotIp();

    setState(() {
      _isRunning = true;
      _serverUrl = 'http://$ip:${_server!.port}';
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
                    '1. بيانات نقطة الاتصال (فعّلها من إعدادات هاتفك بنفس البيانات):',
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
              onPressed: _pickApkFile,
              icon: const Icon(Icons.android, color: Colors.greenAccent),
              label: Text(
                _apkFilePath == null
                    ? '2. اختر ملف الـ APK المحفوظ بجهازك'
                    : 'الملف المحدد: ${_apkFilePath!.split('/').last}',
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
                title: 'امسح الكود للاتصال بالشبكة تلقائياً',
                data: wifiQrData,
              ),
              const SizedBox(height: 16),
              _buildQrCard(
                step: 'الخطوة الثانية للزبون',
                title: 'امسح الكود لفتح صفحة التحميل فوراً',
                data: _serverUrl!,
                footer: _serverUrl!,
              ),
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
