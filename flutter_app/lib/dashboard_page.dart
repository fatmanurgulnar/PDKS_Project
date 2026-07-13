import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'login_page.dart';
import 'attendance_page.dart';
import 'history_page.dart';
import 'hr_review_page.dart';
import 'qr_page.dart';

class DashboardPage extends StatefulWidget {
  final String tckn;
  final String name;
  final String role;
  final int userId;

  const DashboardPage({
    super.key,
    required this.tckn,
    required this.name,
    required this.role,
    required this.userId,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      DashboardHome(
        tckn: widget.tckn,
        name: widget.name,
      ),
      AttendancePage(
        tckn: widget.tckn,
      ),  
      HistoryPage(
        tckn: widget.tckn,
      ),
      if (widget.role.trim().toLowerCase() == "admin")
         HRReviewPage(
          adminId: widget.userId,
         ),
    ];

    final List<BottomNavigationBarItem> navItems = [
      const BottomNavigationBarItem(
        icon: Icon(Icons.home),
        label: "Ana Sayfa",
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.access_time),
        label: "Hareketler",
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.event_note),
        label: "Geçmiş",
      ),
      if (widget.role.trim().toLowerCase() == "admin")
        const BottomNavigationBarItem(
          icon: Icon(Icons.groups),
          label: "İK",
        ),
    ];

    return Scaffold(
      body: pages[selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: selectedIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        items: navItems,
      ),
    );
  }
}

class DashboardHome extends StatefulWidget {
  final String tckn;
  final String name;

  const DashboardHome({
    super.key,
    required this.tckn,
    required this.name,
  });

  @override
  State<DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends State<DashboardHome> {
  final String baseUrl = "http://192.168.1.184:8000";

  bool isLoading = true;
  String checkIn = "--";
  String checkOut = "--";
  String workedTime = "0 Saat 0 Dakika";
  String statusText = "Henüz giriş yapılmadı";
  bool needHRReview = false;

  @override
  void initState() {
    super.initState();
    fetchDashboard();
  }

  Future<void> fetchDashboard() async {
    try {
      final response = await http
          .get(Uri.parse("$baseUrl/dashboard/${widget.tckn}"))
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if (data["status"] == "success") {
        setState(() {
          checkIn = data["check_in"];
          checkOut = data["check_out"];
          workedTime = data["worked_time"];
          statusText = data["status_text"];
          needHRReview = data["need_hr_review"];
          isLoading = false;
        });
      } else {
        setState(() {
          statusText = data["message"] ?? "Veri alınamadı";
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        statusText = "Sunucuya bağlanılamadı";
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isWorking = statusText == "Çalışıyor";

   return RefreshIndicator(
  onRefresh: fetchDashboard,
  child: SingleChildScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // HOŞ GELDİN + ÇIKIŞ BUTONU
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Text(
              "Hoş Geldin 👋",
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: IconButton(
                tooltip: "Çıkış Yap",
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const LoginPage(),
                    ),
                  );
                },
                icon: const Icon(
                  Icons.logout_rounded,
                  color: Colors.red,
                  size: 27,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 6),

        Text(
          widget.name,
          style: const TextStyle(
            fontSize: 19,
            color: Colors.black54,
          ),
        ),

        const SizedBox(height: 16),

        // BUGÜNKÜ DURUM KARTI
        SizedBox(
          width: double.infinity,
          child: Card(
            elevation: 6,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 28,
              ),
              child: isLoading
                  ? const SizedBox(
                      height: 280,
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : Column(
                      children: [
                        Icon(
                          Icons.access_time_filled,
                          color: isWorking ? Colors.green : Colors.red,
                          size: 60,
                        ),

                        const SizedBox(height: 18),

                        const Text(
                          "Bugünkü Durum",
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 20),

                        Text(
                          statusText,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isWorking ? Colors.green : Colors.red,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 26),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Column(
                              children: [
                                const Text(
                                  "Giriş",
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  checkIn,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              height: 48,
                              width: 1,
                              color: Colors.grey.shade300,
                            ),
                            Column(
                              children: [
                                const Text(
                                  "Çıkış",
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  checkOut,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 25),
                        const Divider(),
                        const SizedBox(height: 18),

                        const Text(
                          "Toplam Çalışma Süresi",
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                          ),
                        ),

                        const SizedBox(height: 8),

                        Text(
                          workedTime,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),

                        if (needHRReview) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              "İK incelemesi gerekiyor",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.orange,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),

        const SizedBox(height: 17),

        // QR OLUŞTUR BUTONU
        SizedBox(
          width: double.infinity,
          height: 84,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => QRPage(
                    tckn: widget.tckn,
                  ),
                ),
              );
            },
            icon: const Icon(
              Icons.qr_code_2_rounded,
              size: 36,
            ),
            label: const Text(
              "QR Oluştur",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              elevation: 7,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),

        const SizedBox(height: 20),
      ],
    ),
  ),
);
  }
}