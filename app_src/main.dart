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

/// شبكة أمير فون: اكتشاف عبر UDP broadcast + رسائل مباشرة عبر TCP. بدون سيرفر.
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
      _udp!.li
