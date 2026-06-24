import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

void main() {
  runApp(const BilgeNotApp());
}

class BilgeNotApp extends StatelessWidget {
  const BilgeNotApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BilgeNot',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF6750A4), useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const String baseUrl = 'https://bilgenot.onrender.com';
  static const Duration _timeout = Duration(seconds: 300);

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _textController = TextEditingController();

  Uint8List? _imageBytes;
  double? _confidence;
  bool _ocrDone = false;
  String _resultTitle = '';
  String _resultBody = '';
  bool _loading = false;
  String _loadingLabel = '';

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? picked =
          await _picker.pickImage(source: source, imageQuality: 90);
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _imageBytes = bytes;
          _confidence = null;
          _ocrDone = false;
          _textController.clear();
          _resultTitle = '';
          _resultBody = '';
        });
      }
    } catch (e) {
      _showResult('Hata', 'Fotoğraf alınamadı:\n$e');
    }
  }

  Future<void> _runOcr() async {
    if (_imageBytes == null) return;
    _startLoading('Metin çıkarılıyor...');
    try {
      final request =
          http.MultipartRequest('POST', Uri.parse('$baseUrl/api/ocr'));
      request.files.add(http.MultipartFile.fromBytes('file', _imageBytes!,
          filename: 'note.jpg'));
      final streamed = await request.send().timeout(_timeout);
      final response = await http.Response.fromStream(streamed);
      final body = utf8.decode(response.bodyBytes);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(body);
        final textData = decoded['text'];
        if (textData is Map) {
          setState(() {
            _textController.text = (textData['extracted_text'] ?? '').toString();
            final conf = textData['confidence_score'];
            _confidence = (conf is num) ? conf.toDouble() : null;
            _ocrDone = true;
            _resultTitle = '';
            _resultBody = '';
          });
        } else {
          _showResult('OCR Hatası', textData.toString());
        }
      } else {
        _showResult('Hata',
            'Sunucu hatası (kod ${response.statusCode}). Birazdan tekrar dene.');
      }
    } catch (e) {
      _showResult('Hata', 'Bağlantı sorunu:\n$e');
    } finally {
      _stopLoading();
    }
  }

  Future<void> _callAi(String endpoint, String title) async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _startLoading('$title hazırlanıyor...');
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl$endpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'text': text}),
          )
          .timeout(_timeout);
      final body = utf8.decode(response.bodyBytes);

      if (response.statusCode == 200) {
        final result = (jsonDecode(body)['data'] ?? '').toString();
        _showResult(title, result);
      } else {
        _showResult(title,
            'Sunucu hatası (kod ${response.statusCode}). Yoğunluk olabilir, birazdan tekrar dene.');
      }
    } catch (e) {
      _showResult(title, 'Bağlantı sorunu:\n$e');
    } finally {
      _stopLoading();
    }
  }

  void _startLoading(String label) {
    setState(() {
      _loading = true;
      _loadingLabel = label;
    });
  }

  void _stopLoading() => setState(() => _loading = false);

  void _showResult(String title, String body) {
    setState(() {
      _resultTitle = title;
      _resultBody = body;
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _textController.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('BilgeNot'), centerTitle: true),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 220,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _imageBytes == null
                      ? const Center(
                          child: Text('Bir not fotoğrafı çek ya da seç',
                              style: TextStyle(color: Colors.grey)))
                      : Image.memory(_imageBytes!, fit: BoxFit.contain),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (!kIsWeb)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _loading
                              ? null
                              : () => _pickImage(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Kamera'),
                        ),
                      ),
                    if (!kIsWeb) const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _loading
                            ? null
                            : () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library),
                        label: Text(kIsWeb ? 'Fotoğraf Seç' : 'Galeri'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: (_loading || _imageBytes == null) ? null : _runOcr,
                  icon: const Icon(Icons.text_snippet),
                  label: const Text('Metne Çevir (OCR)'),
                ),
                if (_confidence != null) ...[
                  const SizedBox(height: 8),
                  Text('Okuma güveni: %${(_confidence! * 100).toStringAsFixed(0)}',
                      style:
                          TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                ],
                if (_ocrDone) ...[
                  const SizedBox(height: 16),
                  const Text('Çıkarılan Metin (düzenleyebilirsin)',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _textController,
                    maxLines: 6,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      hintText: 'OCR sonucu burada görünür...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: (_loading || !hasText)
                              ? null
                              : () => _callAi('/api/summarize', 'Özet'),
                          icon: const Icon(Icons.summarize),
                          label: const Text('Özet Çıkar'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: (_loading || !hasText)
                              ? null
                              : () => _callAi('/api/quiz', 'Quiz'),
                          icon: const Icon(Icons.quiz),
                          label: const Text('Quiz Oluştur'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                if (_loading)
                  Center(
                    child: Column(children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 8),
                      Text(_loadingLabel,
                          style: TextStyle(color: Colors.grey.shade600)),
                    ]),
                  ),
                if (!_loading && _resultBody.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3EFFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFD9CCFF)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_resultTitle,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 8),
                        SelectableText(_resultBody),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}