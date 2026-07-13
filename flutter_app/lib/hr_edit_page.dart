import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class HREditPage extends StatefulWidget {
  final Map<String, String> record;
  final int adminId;

  const HREditPage({
    super.key,
    required this.record,
    required this.adminId,
  });

  @override
  State<HREditPage> createState() => _HREditPageState();
}

class _HREditPageState extends State<HREditPage> {
  late TimeOfDay checkInTime;
  late TimeOfDay checkOutTime;

  @override
  void initState() {
    super.initState();

    checkInTime = _parseTime(widget.record["checkIn"]!);
    checkOutTime = _parseTime(widget.record["checkOut"]!);
  }

  TimeOfDay _parseTime(String? time) {
  if (time == null || time.isEmpty || time == "null" || time == "--") {
    return const TimeOfDay(hour: 0, minute: 0);
  }

  String cleanTime = time;

  if (cleanTime.contains(" ")) {
    cleanTime = cleanTime.split(" ")[1];
  }

  final parts = cleanTime.split(":");

  return TimeOfDay(
    hour: int.tryParse(parts[0]) ?? 0,
    minute: int.tryParse(parts.length > 1 ? parts[1] : "0") ?? 0,
  );
}

String _formatTime(TimeOfDay time) {
  final hour = time.hour.toString().padLeft(2, "0");
  final minute = time.minute.toString().padLeft(2, "0");
  return "$hour:$minute";
}

  Future<void> _selectCheckInTime() async {
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: checkInTime,
      initialEntryMode: TimePickerEntryMode.input,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            alwaysUse24HourFormat: true,
          ),
          child: child!,
        );
      },
    );

    if (selectedTime != null) {
      setState(() {
        checkInTime = selectedTime;
      });
    }
  }

  Future<void> _selectCheckOutTime() async {
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: checkOutTime,
      initialEntryMode: TimePickerEntryMode.input,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            alwaysUse24HourFormat: true,
          ),
          child: child!,
        );
      },
    );

    if (selectedTime != null) {
      setState(() {
        checkOutTime = selectedTime;
      });
    }
  }

  Future<void> saveAndApprove() async {
  try {
    final response = await http.post(
      Uri.parse("http://192.168.1.184:8000/hr/update-review"),
      headers: {
        "Content-Type": "application/json",
      },
      body: jsonEncode({
        "id": int.parse(widget.record["id"]!),
        "checkIn": _formatTime(checkInTime),
        "checkOut": _formatTime(checkOutTime),
        "editedBy": widget.adminId,
      }),
    );

    print("UPDATE STATUS: ${response.statusCode}");
    print("UPDATE BODY: ${response.body}");

    if (response.statusCode != 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Backend hatası: ${response.body}"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final data = jsonDecode(response.body);

    if (data["status"] == "success") {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Kayıt güncellendi ve onaylandı"),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(data["message"] ?? "Güncelleme başarısız"),
          backgroundColor: Colors.red,
        ),
      );
    }
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Hata: $e"),
        backgroundColor: Colors.red,
      ),
    );
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Kayıt Düzenle"),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.record["name"]!,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              widget.record["date"]!,
              style: const TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),

            const SizedBox(height: 30),

            const Text(
              "Giriş Saati",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            ListTile(
              tileColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.login, color: Colors.green),
              title: Text(
                _formatTime(checkInTime),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              trailing: const Icon(Icons.edit),
              onTap: _selectCheckInTime,
            ),

            const SizedBox(height: 20),

            const Text(
              "Çıkış Saati",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            ListTile(
              tileColor: Colors.grey.shade100,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.logout, color: Colors.red),
              title: Text(
                _formatTime(checkOutTime),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              trailing: const Icon(Icons.edit),
              onTap: _selectCheckOutTime,
            ),

            const Spacer(),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
                onPressed: saveAndApprove,
                icon: const Icon(Icons.check),
                label: const Text(
                  "Kaydet ve Onayla",
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}