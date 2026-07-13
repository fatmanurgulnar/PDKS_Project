import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'hr_edit_page.dart';

class HRReviewPage extends StatefulWidget {
  final int adminId;

  const HRReviewPage({
    super.key,
    required this.adminId,
  });

  @override
  State<HRReviewPage> createState() => _HRReviewPageState();
}

class _HRReviewPageState extends State<HRReviewPage> {
  bool isLoading = true;

  List<Map<String, String>> records = [];

  @override
  void initState() {
    super.initState();
    fetchHRReviews();
  }

  Future<void> fetchHRReviews() async {
    try {
      final response = await http
          .get(
            Uri.parse(
              "http://192.168.1.184:8000/hr/reviews",
            ),
          )
          .timeout(
            const Duration(seconds: 5),
          );

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (data["status"] == "success") {
        setState(() {
          records = List<Map<String, String>>.from(
            data["records"].map(
              (item) => {
                "id": item["id"].toString(),
                "name": item["name"].toString(),
                "date": item["date"].toString(),
                "checkIn": item["checkIn"].toString(),
                "checkOut": item["checkOut"].toString(),
              },
            ),
          );

          isLoading = false;
        });
      } else {
        setState(() {
          records = [];
          isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Kayıtlar alınamadı: $e",
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "İK Paneli",
          style: TextStyle(
            color: Colors.blue,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    body: isLoading
    ? const Center(
        child: CircularProgressIndicator(),
      )
    : records.isEmpty
        ? const Center(
            child: Text(
              "İnceleme bekleyen kayıt bulunmamaktadır.",
            ),
          )
        : RefreshIndicator(
            onRefresh: fetchHRReviews,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: records.length,
              itemBuilder: (context, index) {
                final record = records[index];

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    title: Text(
                      record["name"] ?? "",
                    ),
                    subtitle: Text(
                      "Tarih: ${record["date"]}\n"
                      "Giriş: ${record["checkIn"]} - "
                      "Çıkış: ${record["checkOut"]}",
                    ),
                    trailing: ElevatedButton(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HREditPage(
                              record: record,
                              adminId: widget.adminId,
                            ),
                          ),
                        );

                        fetchHRReviews();
                      },
                      child: const Text("Düzenle"),
                    ),
                  ),
                );
              },
            ),
          ),
              
    );
            
    
  }
}