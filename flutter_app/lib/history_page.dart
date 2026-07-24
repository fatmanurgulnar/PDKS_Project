import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_app/api_config.dart';class HistoryPage extends StatefulWidget {
  final String tckn;

  const HistoryPage({
    super.key,
    required this.tckn,
  });

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  

  bool isLoading = true;
  String? errorMessage;
  List history = [];

  @override
  void initState() {
    super.initState();
    fetchHistory();
  }

  Future<void> fetchHistory() async {
    try {
      final response = await http
          .get(Uri.parse("${ApiConfig.baseUrl}/history/${widget.tckn}"))
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if (data["status"] == "success") {
        setState(() {
          history = data["history"];
          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage = data["message"] ?? "Geçmiş alınamadı";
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

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (errorMessage != null) {
      return Center(child: Text(errorMessage!));
    }

    if (history.isEmpty) {
      return const Center(child: Text("Geçmiş kayıt bulunamadı"));
    }

    return RefreshIndicator(
      onRefresh: fetchHistory,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 38, 16, 16),
        itemCount: history.length,
        itemBuilder: (context, index) {
          final item = history[index];

          return Card(
            elevation: 4,
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item["work_date"],
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Giriş: ${item["check_in"]}"),
                      Text("Çıkış: ${item["check_out"]}"),
                    ],
                  ),

                  const SizedBox(height: 10),

                  Text(
                    "Toplam: ${item["worked_time"]}",
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  if (item["need_hr_review"] == true) ...[
                    const SizedBox(height: 10),
                    const Text(
                      "İK incelemesi gerekiyor",
                      style: TextStyle(
                        color: Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}