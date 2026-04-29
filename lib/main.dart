import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:porcupine_flutter/porcupine.dart';
import 'package:porcupine_flutter/porcupine_manager.dart';
import 'package:porcupine_flutter/porcupine_error.dart';

const _kCompileTimeAccessKey = String.fromEnvironment('PICOVOICE_ACCESS_KEY');

void main() => runApp(const KwsApp());

class KwsApp extends StatelessWidget {
  const KwsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KWS Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const KwsHome(),
    );
  }
}

class KwsHome extends StatefulWidget {
  const KwsHome({super.key});

  @override
  State<KwsHome> createState() => _KwsHomeState();
}

class _KwsHomeState extends State<KwsHome> {
  static const _keywords = <BuiltInKeyword>[
    BuiltInKeyword.PORCUPINE,
    BuiltInKeyword.BUMBLEBEE,
    BuiltInKeyword.COMPUTER,
    BuiltInKeyword.JARVIS,
    BuiltInKeyword.HEY_GOOGLE,
    BuiltInKeyword.HEY_SIRI,
    BuiltInKeyword.ALEXA,
  ];

  final TextEditingController _keyController = TextEditingController(
    text: _kCompileTimeAccessKey,
  );

  PorcupineManager? _manager;
  bool _listening = false;
  String _status = 'Idle';
  String _lastDetected = '—';
  int _detectionCount = 0;

  @override
  void dispose() {
    _manager?.delete();
    _keyController.dispose();
    super.dispose();
  }

  Future<bool> _ensureMicPermission() async {
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<void> _start() async {
    final accessKey = _keyController.text.trim();
    if (accessKey.isEmpty) {
      setState(() => _status = 'Paste your Picovoice AccessKey first');
      return;
    }
    if (!await _ensureMicPermission()) {
      setState(() => _status = 'Microphone permission denied');
      return;
    }
    try {
      _manager = await PorcupineManager.fromBuiltInKeywords(
        accessKey,
        _keywords,
        _onKeywordDetected,
        errorCallback: (PorcupineException err) {
          if (!mounted) return;
          setState(() => _status = 'Error: ${err.message}');
        },
      );
      await _manager!.start();
      if (!mounted) return;
      setState(() {
        _listening = true;
        _status = 'Listening — try saying any keyword below';
      });
    } on PorcupineException catch (e) {
      setState(() => _status = 'Init failed: ${e.message}');
    }
  }

  Future<void> _stop() async {
    await _manager?.stop();
    await _manager?.delete();
    _manager = null;
    if (!mounted) return;
    setState(() {
      _listening = false;
      _status = 'Stopped';
    });
  }

  void _onKeywordDetected(int index) {
    if (!mounted) return;
    setState(() {
      _lastDetected = _keywords[index].name;
      _detectionCount += 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('On-device KWS')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _keyController,
                enabled: !_listening,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Picovoice AccessKey',
                  helperText: 'Get one free at console.picovoice.ai',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _listening ? _stop : _start,
                icon: Icon(_listening ? Icons.stop : Icons.mic),
                label: Text(_listening ? 'Stop' : 'Start listening'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 24),
              Text(_status, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Last detected', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 4),
                      Text(
                        _lastDetected,
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Detections: $_detectionCount',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text('Try saying:', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _keywords
                    .map((k) => Chip(label: Text(k.name)))
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
