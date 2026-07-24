import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_app/api_config.dart';class AttendancePage extends StatefulWidget {
  final String tckn;

  const AttendancePage({
    super.key,
    required this.tckn,
  });

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
 

  bool isLoading = true;
  List movements = [];
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    fetchMovements();
  }

  Future<void> fetchMovements() async {
    try {
      final response = await http
          .get(Uri.parse("${ApiConfig.baseUrl}/movements/${widget.tckn}"))
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if (data["status"] == "success") {
        setState(() {
          movements = data["movements"];
          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage = data["message"];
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

  String getDisplayType(String type) {
  switch (type) {
    case "CheckIn":
      return "Giriş";
    case "CheckOut":
      return "Çıkış";
    default:
      return type;
  }
}

  IconData getIcon(String type) {
    switch (type) {
      case "Giriş":
      case "CheckIn":
      
        return Icons.login;

      case "Çıkış":
      case "CheckOut":

        return Icons.logout;

      default:
        return Icons.access_time;
    }
  }

  Color getColor(String type) {
    switch (type) {
      case "Giriş":
      case "CheckIn":
        return Colors.green;

      case "Çıkış":
      case "CheckOut":
    
        return Colors.red;

      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Text(errorMessage!),
      );
    }

    if (movements.isEmpty) {
      return const Center(
        child: Text("Bugün hareket bulunamadı.",
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: fetchMovements,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 38, 16, 16),
        itemCount: movements.length,
        itemBuilder: (context, index) {
          final item = movements[index];

          return Card(
            elevation: 4,
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: getColor(item["type"]),
                child: Icon(
                  getIcon(item["type"]),
                  color: Colors.white,
                ),
              ),
              title: Text(
                getDisplayType(item["type"]),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
              trailing: Text(
                item["time"],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}