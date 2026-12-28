import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

void main() => runApp(const MaterialApp(home: Home()));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final url = TextEditingController(text: 'ws://100.x.x.x:7880');
  final token = TextEditingController();
  Room? room;
  String status = 'Не подключено';
  bool busy = false;

  Future<void> toggle() async {
    setState(() => busy = true);
    try {
      if (room == null) {
        final r = Room();
        await r.connect(url.text.trim(), token.text.trim());
        room = r;
        await r.localParticipant?.setMicrophoneEnabled(true);
        status = 'Подключено';
      } else {
        await room!.disconnect();
        room = null;
        status = 'Не подключено';
      }
    } catch (e) {
      status = 'Ошибка: $e';
    }
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Голосовой канал')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: url, decoration: const InputDecoration(labelText: 'Адрес сервера')),
          TextField(controller: token, decoration: const InputDecoration(labelText: 'Токен')),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: busy ? null : toggle,
              child: Text(room == null ? 'Войти' : 'Выйти')),
          const SizedBox(height: 16),
          Text(status),
        ]),
      );
}
