import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  runApp(MaterialApp(theme: ThemeData.dark(useMaterial3: true), home: const Login()));
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final host = TextEditingController(text: prefs.getString('host') ?? '');
  final email = TextEditingController(text: prefs.getString('email') ?? '');
  final pass = TextEditingController();
  final name = TextEditingController();
  XFile? avatar;
  bool register = false, busy = false;
  String error = '';

  Future<void> submit() async {
    setState(() { busy = true; error = ''; });
    try {
      final ip = host.text.trim();
      final pb = PocketBase('http://$ip:8090');
      if (register) {
        await pb.collection('users').create(body: {
          'email': email.text.trim(),
          'password': pass.text,
          'passwordConfirm': pass.text,
          'name': name.text.trim(),
        }, files: [
          if (avatar != null)
            http.MultipartFile.fromBytes('avatar', await avatar!.readAsBytes(),
                filename: avatar!.name),
        ]);
      }
      await pb.collection('users').authWithPassword(email.text.trim(), pass.text);
      await prefs.setString('host', ip);
      await prefs.setString('email', email.text.trim());
      if (mounted) {
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => Home(pb, ip)));
      }
    } catch (e) {
      error = 'Ошибка: $e';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget field(TextEditingController c, String label, {bool hide = false}) =>
      TextField(controller: c, obscureText: hide,
          decoration: InputDecoration(labelText: label));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(register ? 'Регистрация' : 'Вход')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          field(host, 'IP сервера (100.x.x.x)'),
          field(email, 'Почта'),
          field(pass, 'Пароль (от 8 символов)', hide: true),
          if (register) field(name, 'Имя'),
          if (register)
            TextButton(
              onPressed: () async {
                final f = await ImagePicker().pickImage(source: ImageSource.gallery);
                if (mounted) setState(() => avatar = f);
              },
              child: Text(avatar == null ? 'Выбрать аватарку' : avatar!.name),
            ),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: busy ? null : submit,
              child: Text(register ? 'Зарегистрироваться' : 'Войти')),
          TextButton(
              onPressed: () => setState(() => register = !register),
              child: Text(register ? 'У меня есть аккаунт' : 'Создать аккаунт')),
          Text(error),
        ]),
      );
}

class Home extends StatefulWidget {
  final PocketBase pb;
  final String ip;
  const Home(this.pb, this.ip, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<RecordModel> users = [];
  Room? room;
  bool mic = true, busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    room?.removeListener(refresh);
    room?.disconnect();
    super.dispose();
  }

  void refresh() { if (mounted) setState(() {}); }

  Future<void> load() async {
    try {
      users = await widget.pb.collection('users').getFullList();
    } catch (e) {
      error = '$e';
    }
    refresh();
  }

  Future<void> toggle() async {
    setState(() { busy = true; error = ''; });
    try {
      if (room == null) {
        final data = await widget.pb.send('/api/voice-token');
        final r = Room();
        await r.connect('ws://${widget.ip}:7880', data['token']);
        r.addListener(refresh);
        room = r;
        mic = true;
        await r.localParticipant?.setMicrophoneEnabled(true);
      } else {
        room!.removeListener(refresh);
        await room!.disconnect();
        room = null;
      }
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  bool inCall(String id) =>
      room != null &&
      (room!.localParticipant?.identity == id ||
          room!.remoteParticipants.values.any((p) => p.identity == id));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Друзья'), actions: [
          IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
        ]),
        body: ListView(children: [
          for (final u in users)
            ListTile(
              leading: CircleAvatar(
                backgroundImage: u.getStringValue('avatar').isEmpty
                    ? null
                    : NetworkImage(widget.pb.files
                        .getURL(u, u.getStringValue('avatar'))
                        .toString()),
              ),
              title: Text(u.getStringValue('name')),
              subtitle: inCall(u.id) ? const Text('В голосовом канале') : null,
            ),
          Padding(padding: const EdgeInsets.all(16), child: Text(error)),
        ]),
        bottomNavigationBar: SafeArea(
          child: Row(children: [
            Expanded(
                child: FilledButton(
                    onPressed: busy ? null : toggle,
                    child: Text(room == null ? 'Войти в общий канал' : 'Выйти'))),
            if (room != null)
              IconButton(
                icon: Icon(mic ? Icons.mic : Icons.mic_off),
                onPressed: () async {
                  mic = !mic;
                  await room!.localParticipant?.setMicrophoneEnabled(mic);
                  refresh();
                },
              ),
          ]),
        ),
      );
}
