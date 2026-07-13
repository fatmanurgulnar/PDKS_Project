import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';

class QRPage extends StatefulWidget {
  final String tckn;

  const QRPage({
    super.key,
    required this.tckn,
  });

  @override
  State<QRPage> createState() => _QRPageState();
}

class _QRPageState extends State<QRPage> {
  String? token;
  int remainingSeconds = 0;
  bool isLoading = false;
  String? errorMessage;
  Timer? timer;

  final String baseUrl = "http://192.168.1.184:8000"; // kendi IP adresinle değiştir

  @override
  void initState() {
    super.initState();
    generateQR();
  }

  Future<void> generateQR() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      token = null;
    });

    timer?.cancel();

    try {
      final response = await http.post(
        Uri.parse("$baseUrl/generate-qr"),
        headers: {
          "Content-Type": "application/json",
        },
        body: jsonEncode({
          "tckn": widget.tckn,
          "device_id": "mobile_device_1",
        }),
      ).timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if (data["status"] == "success") {
        setState(() {
          token = data["token"];
          remainingSeconds = data["expires_in"];
          isLoading = false;
        });

        startTimer();
      } else {
        setState(() {
          errorMessage = data["message"] ?? "QR oluşturulamadı";
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        errorMessage = "Sunucuya bağlanılamadı";
        isLoading = false;
      });
    }
  }

  void startTimer() {
    timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (remainingSeconds > 0) {
        setState(() {
          remainingSeconds--;
        });
      } else {
        timer.cancel();
        setState(() {
          token = null;
        });
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isExpired = token == null && remainingSeconds == 0 && !isLoading;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text("QR Oluştur",
        style: TextStyle(
          color: Colors.blue,
          fontWeight: FontWeight.bold,
          
        ),
        
      ),),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: isLoading
              ? const CircularProgressIndicator()
              : errorMessage != null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: generateQR,
                          child: const Text("Tekrar Dene"),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (token != null) ...[
                          QrImageView(
                            data: token!,
                            size: 240,
                            backgroundColor: Colors.white,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            "Kalan süre: $remainingSeconds saniye",
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],

                        if (isExpired) ...[
                          const Icon(
                            Icons.qr_code_2,
                            size: 90,
                            color: Colors.grey,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            "QR süresi doldu",
                            style: TextStyle(
                              color: Colors.red,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: generateQR,
                            child: const Text("Yeniden Oluştur"),
                          ),
                        ],
                      ],
                    ),
        ),
      ),
    );
  }
}