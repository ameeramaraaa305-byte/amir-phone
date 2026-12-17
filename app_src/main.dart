import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';

const gold = Color(0xFFD4AF5A);
const bg = Color(0xFF0B0B0D);
const panel = Color(0xFF141417);
const discPort = 45454;

class Peer {
  final String id, name, ip;
  final int port;
  final DateTime seen = DateTime.now();
  Peer(this.id, this.name, this.ip, this.port);
}

class Msg {
  final bool mine;
  final String text;
  Msg(this.mine, this.text);
}

class Net extends ChangeNotifier {
  final id = Random().nextInt(1 << 30).toString();
  String name = '';
  String? error;
  final peers = <String, Peer>{};
  final chats = <String, List<Msg>>{};
  ServerSocket? _server;
  RawDatagramSocket? _udp;

  Future<void> start(String n) async {
    name = n;
    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      _server!.listen(_onClient);
      _udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4, discPort, reuseAddress: true);
      _udp!.broadcastEnabled = true;
      _udp!.listen(_onUdp);
      Timer.periodic(const Duration(seconds: 2), (_) => _tick());
      _tick();
    } catch (e) {
      error = '$e';
      notifyListeners();
    }
  }

  void _tick() {
    final b = utf8.encode(
        jsonEncode({'a': 'amir', 'id': id, 'n': name, 'p': _server!.port}));
    _udp?.send(b, InternetAddress('255.255.255.255'), discPort);
    final now = DateTime.now();
    peers.removeWhere((_, p) => now.difference(p.seen).inSeconds > 7);
    notifyListeners();
  }

  void _onUdp(RawSocketEvent e) {
    if (e != RawSocketEvent.read) return;
    final d = _udp?.receive();
    if (d == null) return;
    try {
      final m = jsonDecode(utf8.decode(d.data));
      if (m['a'] != 'amir' || m['id'] == id) return;
      peers[m['id']] = Peer(m['id'], m['n'], d.address.address, m['p']);
      notifyListeners();
    } catch (_) {}
  }

  void _onClient(Socket c) async {
    try {
      final m = jsonDecode(await utf8.decoder.bind(c).join());
      chats.putIfAbsent(m['id'], () => []).add(Msg(false, m['text']));
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> send(Peer p, String text) async {
    try {
      final s = await Socket.connect(p.ip, p.port,
          timeout: const Duration(seconds: 3));
      s.write(jsonEncode({'id': id, 'text': text}));
      await s.flush();
      await s.close();
      chats.putIfAbsent(p.id, () => []).add(Msg(true, text));
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }
}

final net = Net();

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        builder: (c, w) =>
            Directionality(textDirection: TextDirection.rtl, child: w!),
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: bg,
          colorScheme: const ColorScheme.dark(primary: gold),
          appBarTheme: const AppBarTheme(backgroundColor: panel),
        ),
        home: const Setup(),
      );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => ShaderMask(
        shaderCallback: (r) => const LinearGradient(
                colors: [gold, Color(0xFFF0D58A), gold])
            .createShader(r),
        child: const Text('أمير فون',
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                fontFamily: 'serif',
                color: Colors.white)),
      );
}

Widget avatar(String n, {double r = 22}) => CircleAvatar(
      radius: r,
      backgroundColor: gold,
      foregroundColor: Colors.black,
      child: Text(n.isEmpty ? '؟' : n[0],
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
    );

class Setup extends StatefulWidget {
  const Setup({super.key});
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  final c = TextEditingController();
  Future<void> go() async {
    final n = c.text.trim();
    if (n.isEmpty) return;
    await net.start(n);
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => const Home()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Brand(),
              const SizedBox(height: 8),
              const Text('مراسلة مباشرة بدون سيرفرات',
                  style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 32),
              TextField(
                controller: c,
                textAlign: TextAlign.center,
                onSubmitted: (_) => go(),
                decoration: const InputDecoration(
                    hintText: 'اسمك الظاهر للآخرين',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: gold, foregroundColor: Colors.black),
                    onPressed: go,
                    child: const Text('ابدأ')),
              ),
            ]),
          ),
        ),
      );
}

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: net,
        builder: (context, _) {
          final ps = net.peers.values.toList();
          return Scaffold(
            appBar: AppBar(title: const Brand()),
            body: net.error != null
                ? Center(child: Text('خطأ في الشبكة: ${net.error}'))
                : ps.isEmpty
                    ? const Center(
                        child: Text('جارٍ البحث عن أجهزة قريبة…',
                            style: TextStyle(color: Colors.grey)))
                    : ListView(children: [
                        Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('الأجهزة القريبة · ${ps.length}',
                                style: const TextStyle(color: gold))),
                        for (final p in ps)
                          ListTile(
                            leading: avatar(p.name),
                            title: Text(p.name),
                            subtitle: Text(net.chats[p.id]?.last.text ??
                                'متصل الآن'),
                            onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => Chat(p))),
                          ),
                      ]),
          );
        },
      );
}

class Chat extends StatefulWidget {
  final Peer p;
  const Chat(this.p, {super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final c = TextEditingController();
  Future<void> send() async {
    final t = c.text.trim();
    if (t.isEmpty) return;
    c.clear();
    final ok = await net.send(widget.p, t);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر الإرسال، الجهاز غير متاح')));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: net,
        builder: (context, _) {
          final ms = net.chats[widget.p.id] ?? [];
          return Scaffold(
            appBar: AppBar(
                title: Row(children: [
              avatar(widget.p.name, r: 18),
              const SizedBox(width: 10),
              Text(widget.p.name),
            ])),
            body: Column(children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: ms.length,
                  itemBuilder: (_, i) {
                    final m = ms[i];
                    return Align(
                      alignment: m.mine
                          ? AlignmentDirectional.centerEnd
                          : AlignmentDirectional.centerStart,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * .78),
                        decoration: BoxDecoration(
                          color: m.mine
                              ? const Color(0xFF3A2F14)
                              : const Color(0xFF1B1B1F),
                          border: Border.all(
                              color: m.mine ? gold : const Color(0xFF26252A)),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(m.text, style: const TextStyle(fontSize: 16)),
                      ),
                    );
                  },
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: c,
                        onSubmitted: (_) => send(),
                        decoration: InputDecoration(
                            hintText: 'اكتب رسالة…',
                            filled: true,
                            fillColor: panel,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24))),
                      ),
                    ),
                    IconButton(
                        onPressed: send,
                        icon: const Icon(Icons.send, color: gold)),
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}
