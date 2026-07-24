
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';
import 'branch_manager_page.dart';
import 'default_schedule_page.dart';
import 'schedule_page.dart';
import 'assigned_schedules_page.dart';

void main() {

  runApp(const HRWebPanelApp());
}

class HRWebPanelApp extends StatelessWidget {
  const HRWebPanelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PDKS İK Paneli',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F7FB),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: Colors.grey.shade300,
            ),
          ),
        ),
      ),
      home: const HRLoginPage(),
    );
  }
}
class HRLoginPage extends StatefulWidget {
  const HRLoginPage({super.key});

  @override
  State<HRLoginPage> createState() => _HRLoginPageState();
}

class _HRLoginPageState extends State<HRLoginPage> {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  final TextEditingController tcknController =
      TextEditingController();

  final TextEditingController passwordController =
      TextEditingController();

  bool isLoading = false;
  bool obscurePassword = true;
  String? errorMessage;

  Future<void> login() async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/login'),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'tckn': tcknController.text.trim(),
              'password': passwordController.text,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      if (!mounted) return;

      if (decodedData is! Map<String, dynamic>) {
        setState(() {
          errorMessage =
              'Sunucudan geçersiz cevap alındı.';
          isLoading = false;
        });
        return;
      }

      final Map<String, dynamic> data =
          decodedData;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final String normalizedRole =
            data['role']?.toString().trim().toLowerCase() ?? '';

        if (normalizedRole != 'admin' &&
            normalizedRole != 'branchmanager') {
          setState(() {
             errorMessage =
          'Bu panele yalnızca Admin veya Şube Müdürü giriş yapabilir.';
             isLoading = false;
    });
          return;
  }

        final int userId =
           int.tryParse(data['user_id'].toString()) ?? 0;

        final String userName =
           data['name']?.toString() ?? 'Kullanıcı';

        if (!mounted) return;

        if (normalizedRole == 'branchmanager') {
         Navigator.of(context).pushReplacement(
           MaterialPageRoute(
            builder: (_) => BranchManagerPage(
             userId: userId,
             name: userName,
        ),
      ),
      );
          return;
  }

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
           builder: (_) => HRPanelPage(
             adminId: userId,
             adminName: userName,
      ),
    ),
  );
}       else {
        setState(() {
          errorMessage =
            data['message']?.toString() ??
             'TC kimlik numarası veya şifre hatalı.';
          isLoading = false;
  });
}
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucuya bağlanılamadı: $e';
        isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    tcknController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFFEAF2FF),
              Color(0xFFF7F9FC),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 430,
              ),
              child: Card(
                color: Colors.white,
                elevation: 5,
                child: Padding(
                  padding: const EdgeInsets.all(34),
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.fingerprint,
                          size: 70,
                          color: Colors.blue,
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'PDKS İK PANELİ',
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Yönetim paneline giriş yapın',
                          style: TextStyle(
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 30),

                        TextFormField(
                          controller: tcknController,
                          keyboardType: TextInputType.number,
                          maxLength: 11,
                          enabled: !isLoading,
                          validator: (value) {
                            final text =
                                value?.trim() ?? '';

                            if (text.isEmpty) {
                              return 'TC kimlik numarası boş bırakılamaz.';
                            }

                            if (text.length != 11) {
                              return 'TC kimlik numarası 11 haneli olmalıdır.';
                            }

                            if (int.tryParse(text) == null) {
                              return 'Sadece sayı giriniz.';
                            }

                            return null;
                          },
                          decoration: const InputDecoration(
                            labelText: 'TC Kimlik No',
                            prefixIcon:
                                Icon(Icons.badge_outlined),
                            counterText: '',
                          ),
                          onFieldSubmitted: (_) {
                            if (!isLoading) {
                              login();
                            }
                          },
                        ),

                        const SizedBox(height: 18),

                        TextFormField(
                          controller: passwordController,
                          obscureText: obscurePassword,
                          enabled: !isLoading,
                          validator: (value) {
                            if (value == null ||
                                value.isEmpty) {
                              return 'Şifre boş bırakılamaz.';
                            }

                            return null;
                          },
                          decoration: InputDecoration(
                            labelText: 'Şifre',
                            prefixIcon:
                                const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  obscurePassword =
                                      !obscurePassword;
                                });
                              },
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                            ),
                          ),
                          onFieldSubmitted: (_) {
                            if (!isLoading) {
                              login();
                            }
                          },
                        ),

                        if (errorMessage != null) ...[
                          const SizedBox(height: 18),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius:
                                  BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.red.shade200,
                              ),
                            ),
                            child: Text(
                              errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.red,
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 24),

                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed:
                                isLoading ? null : login,
                            icon: isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.login),
                            label: Text(
                              isLoading
                                  ? 'Giriş yapılıyor...'
                                  : 'Giriş Yap',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
class HRPanelPage extends StatefulWidget {
  final int adminId;
  final String adminName;

  const HRPanelPage({
    super.key,
    required this.adminId,
    required this.adminName,
  });

  @override
  State<HRPanelPage> createState() => _HRPanelPageState();
}

class _HRPanelPageState extends State<HRPanelPage> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const HRDashboardPage(),
      const AddEmployeePage(),
      const EmployeesPage(),
      const AttendanceMovementsPage(),
      const HRReviewsPage(),
      SchedulePage(
        userId: widget.adminId,
        role: 'Admin',
      ),
      AssignedSchedulesPage(
         userId: widget.adminId,
         role: 'Admin',
      ),   
      DefaultSchedulePage(
        userId:widget.adminId,
        isBranchManager: false,
      ),
      const HolidaysPage(),
      const XMLExportPage(),
];

    return Scaffold(
      body: Row(
        children: [
          Container(
            color: Colors.white,
            child: NavigationRail(
              extended: true,
              minExtendedWidth: 230,
              selectedIndex: selectedIndex,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    Icon(
                      Icons.fingerprint,
                      size: 48,
                      color: Colors.blue,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'PDKS İK PANELİ',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
trailing: Padding(
  padding: const EdgeInsets.only(top: 30),
   child: Column(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              widget.adminName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) =>
                        const HRLoginPage(),
                  ),
                  (route) => false,
                );
              },
              icon: const Icon(Icons.logout),
              label: const Text('Çıkış Yap'),
            ),
          ],
        ),
      ),
    ],
  ),
),
              destinations: const [
                 NavigationRailDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: Text('Ana Sayfa'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.person_add_alt_1_outlined),
                  selectedIcon: Icon(Icons.person_add_alt_1),
                  label: Text('Çalışan Ekle'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.groups_outlined),
                  selectedIcon: Icon(Icons.groups),
                  label: Text('Çalışanlar'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.swap_vert_outlined),
                  selectedIcon: Icon(Icons.swap_vert),
                  label: Text('Hareketler'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.fact_check_outlined),
                  selectedIcon: Icon(Icons.fact_check),
                  label: Text('İK İncelemeleri'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month),
                  label: Text('Vardiya Atama'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.view_list_outlined),
                  selectedIcon: Icon(Icons.view_list),
                  label: Text('Atanan Vardiyalar'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.schedule_outlined),
                  selectedIcon: Icon(Icons.schedule),
                  label: Text('Normal Çalışma'),
                ),  
                NavigationRailDestination(
                  icon: Icon(Icons.event_outlined),
                  selectedIcon: Icon(Icons.event),
                  label: Text('Tatil Günleri'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.file_download_outlined),
                  selectedIcon: Icon(Icons.file_download),
                  label: Text('XML Aktar'),
                ),
              ],
              onDestinationSelected: (index) {
                setState(() {
                  selectedIndex = index;
                });
              },
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: pages[selectedIndex],
          ),
        ],
      ),
    );
  }
}
class HRDashboardPage extends StatefulWidget {
  const HRDashboardPage({super.key});

  @override
  State<HRDashboardPage> createState() =>
      _HRDashboardPageState();
}

class _HRDashboardPageState
    extends State<HRDashboardPage> {
  bool isLoading = true;
  String? errorMessage;

  int totalEmployees = 0;
  int checkedInToday = 0;
  int pendingReviews = 0;

  @override
  void initState() {
    super.initState();
    fetchDashboard();
  }

  Future<void> fetchDashboard() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/admin/dashboard-summary',
            ),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final Map<String, dynamic> summary =
            Map<String, dynamic>.from(
          data['summary'] ?? {},
        );

        setState(() {
          totalEmployees = int.tryParse(
                summary['total_employees']
                    .toString(),
              ) ??
              0;

          checkedInToday = int.tryParse(
                summary['checked_in_today']
                    .toString(),
              ) ??
              0;

          pendingReviews = int.tryParse(
                summary['pending_reviews']
                    .toString(),
              ) ??
              0;

          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage =
              data['message']?.toString() ??
                  'Dashboard bilgileri alınamadı.';

          isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucuya bağlanılamadı: $e';

        isLoading = false;
      });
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 50,
              color: Colors.red,
            ),
            const SizedBox(height: 12),
            Text(
              errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: fetchDashboard,
              icon: const Icon(Icons.refresh),
              label: const Text('Tekrar Dene'),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Genel Bakış',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Personel devam durumunun güncel özeti.',
                      style: TextStyle(
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: fetchDashboard,
                icon: const Icon(Icons.refresh),
                label: const Text('Yenile'),
              ),
            ],
          ),

          const SizedBox(height: 28),

          Wrap(
            spacing: 18,
            runSpacing: 18,
            children: [
              buildSummaryCard(
                title: 'Toplam Personel',
                value: totalEmployees,
                icon: Icons.groups,
                color: Colors.blue,
              ),
              buildSummaryCard(
                title: 'Bugün Giriş Yapan',
                value: checkedInToday,
                icon: Icons.login,
                color: Colors.green,
              ),
              buildSummaryCard(
                title: 'İK İncelemesi Bekleyen',
                value: pendingReviews,
                icon: Icons.fact_check_outlined,
                color: pendingReviews == 0
                    ? Colors.green
                    : Colors.orange,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildSummaryCard({
    required String title,
    required int value,
    required IconData icon,
    required Color color,
  }) {
    return SizedBox(
      width: 270,
      height: 140,
      child: Card(
        color: Colors.white,
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: color.withValues(
                    alpha: 0.10,
                  ),
                  borderRadius:
                      BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 29,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment:
                      MainAxisAlignment.center,
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      value.toString(),
                      style: const TextStyle(
                        fontSize: 29,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
class HolidaysPage extends StatefulWidget {
  const HolidaysPage({super.key});

  @override
  State<HolidaysPage> createState() => _HolidaysPageState();
}

class _HolidaysPageState extends State<HolidaysPage> {
  final TextEditingController holidayNameController =
      TextEditingController();

  bool isLoading = true;
  bool isSaving = false;

  String? errorMessage;

  DateTime selectedDate = DateTime.now();

  
  bool isHalfDay = false;



  List<Map<String, dynamic>> branches = [];
  List<HolidayRecord> holidays = [];

  @override
  void initState() {
    super.initState();

    fetchBranches();
    fetchHolidays();
  }

  String formatDateForApi(DateTime date) {
    final year = date.year.toString();

    final month = date.month
        .toString()
        .padLeft(2, '0');

    final day = date.day
        .toString()
        .padLeft(2, '0');

    return '$year-$month-$day';
  }

  String formatDateForDisplay(DateTime date) {
    final day = date.day
        .toString()
        .padLeft(2, '0');

    final month = date.month
        .toString()
        .padLeft(2, '0');

    return '$day.$month.${date.year}';
  }

  Future<void> pickHolidayDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Tatil tarihini seçin',
      cancelText: 'İptal',
      confirmText: 'Tamam',
    );

    if (picked == null) {
      return;
    }

    setState(() {
      selectedDate = picked;
    });
  }

  Future<void> fetchBranches() async {
    try {
      final response = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/branches',
            ),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      if (data['status'] == 'success') {
        final List<dynamic> branchList =
            List<dynamic>.from(
          data['branches'] ?? [],
        );

        setState(() {
          branches = branchList
              .map(
                (item) => Map<String, dynamic>.from(
                  item,
                ),
              )
              .toList();
        });
      }
    } catch (_) {
      // Tatil listesi yine de açılabilsin diye
      // şube hatasını burada ekranı durdurmuyoruz.
    }
  }

  Future<void> fetchHolidays() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/admin/holidays',
            ),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final List<dynamic> holidayList =
            List<dynamic>.from(
          data['holidays'] ?? [],
        );

        setState(() {
          holidays = holidayList
              .map(
                (item) => HolidayRecord.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList();

          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage =
              data['message']?.toString() ??
              'Tatil günleri alınamadı.';

          isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucuya bağlanılamadı: $e';

        isLoading = false;
      });
    }
  }

  Future<void> saveHoliday() async {
    final holidayName =
        holidayNameController.text.trim();

    if (holidayName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tatil adı boş bırakılamaz.',
          ),
          backgroundColor: Colors.red,
        ),
      );

      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final response = await http
          .post(
            Uri.parse(
              '${ApiConfig.baseUrl}/admin/holidays',
            ),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'holiday_date': formatDateForApi(selectedDate),
              'holiday_name': holidayName,
              'is_half_day': isHalfDay,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      final bool success =
          data['status'] == 'success';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            data['message']?.toString() ??
                (
                  success
                      ? 'Tatil günü kaydedildi.'
                      : 'Tatil kaydedilemedi.'
                ),
          ),
          backgroundColor:
              success ? Colors.green : Colors.red,
        ),
      );

      if (success) {
        holidayNameController.clear();

        setState(() {
          selectedDate = DateTime.now();
          isHalfDay = false;
        });

        await fetchHolidays();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tatil kaydedilemedi: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  Future<void> deleteHoliday(
    HolidayRecord holiday,
  ) async {
    final bool? confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Tatil Kaydını Sil',
          ),
          content: Text(
            '${holiday.holidayName} adlı tatil kaydı silinsin mi?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(false);
              },
              child: const Text('İptal'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(true);
              },
              icon: const Icon(Icons.delete),
              label: const Text('Sil'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    try {
      final response = await http
          .delete(
            Uri.parse(
              '${ApiConfig.baseUrl}'
              '/admin/holidays/${holiday.id}',
            ),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      final bool success =
          data['status'] == 'success';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            data['message']?.toString() ??
                (
                  success
                      ? 'Tatil kaydı silindi.'
                      : 'Tatil kaydı silinemedi.'
                ),
          ),
          backgroundColor:
              success ? Colors.green : Colors.red,
        ),
      );

      if (success) {
        await fetchHolidays();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tatil kaydı silinemedi: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  void dispose() {
    holidayNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tatil Günleri',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Tatil günlerini yönetin.',
                      style: TextStyle(
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed:
                    isLoading ? null : fetchHolidays,
                icon: const Icon(Icons.refresh),
                label: const Text('Yenile'),
              ),
            ],
          ),

          const SizedBox(height: 24),

          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed:
                              isSaving ? null : pickHolidayDate,
                          icon: const Icon(
                            Icons.calendar_today,
                          ),
                          label: Text(
                            'Tarih: '
                            '${formatDateForDisplay(selectedDate)}',
                          ),
                        ),
                      ),

                      const SizedBox(width: 14),

                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller:
                              holidayNameController,
                          enabled: !isSaving,
                          decoration:
                              const InputDecoration(
                            labelText: 'Açıklama',
                            prefixIcon: Icon(
                              Icons.edit_calendar,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

       
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Yarım Gün Tatil',
                    ),
                    subtitle: Text(
                      isHalfDay
                          ? 'Bu tarih yarım gün tatil olarak kaydedilecek.'
                          : 'Bu tarih tam gün tatil olarak kaydedilecek.',
                    ),
                    value: isHalfDay,
                    onChanged: isSaving
                        ? null
                        : (value) {
                            setState(() {
                              isHalfDay = value;
                            });
                          },
                  ),

                  const SizedBox(height: 8),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed:
                          isSaving ? null : saveHoliday,
                      icon: isSaving
                          ? const SizedBox(
                              width: 19,
                              height: 19,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.save),
                      label: Text(
                        isSaving
                            ? 'Kaydediliyor...'
                            : 'Tatili Kaydet',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          Expanded(
            child: SizedBox(
               width: double.infinity,
               child: Card(
                 color: Colors.white,
                 clipBehavior: Clip.antiAlias,
                 child: buildHolidayList(),
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget buildHolidayList() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 50,
                color: Colors.red,
              ),
              const SizedBox(height: 12),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: fetchHolidays,
                icon: const Icon(Icons.refresh),
                label: const Text('Tekrar Dene'),
              ),
            ],
          ),
        ),
      );
    }

    if (holidays.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_available_outlined,
              size: 64,
              color: Colors.grey,
            ),
            SizedBox(height: 14),
            Text(
              'Kayıtlı tatil günü bulunmuyor.',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columns: const [
            DataColumn(
              label: Text('Tarih'),
            ),
            DataColumn(
              label: Text('Açıklama'),
            ),
            DataColumn(
              label: Text('Süre'),
            ),
            DataColumn(
              label: Text('İşlem'),
            ),
          ],
          rows: holidays.map((holiday) {
            return DataRow(
              cells: [
                DataCell(
                  Text(holiday.holidayDate),
                ),
                DataCell(
                  Text(holiday.holidayName),
                ),
                DataCell(
                  Chip(
                    label: Text(
                      holiday.isHalfDay
                          ? 'Yarım Gün'
                          : 'Tam Gün',
                    ),
                    backgroundColor:
                        holiday.isHalfDay
                            ? Colors.orange.shade50
                            : Colors.green.shade50,
                  ),
                ),
                DataCell(
                  IconButton(
                    tooltip: 'Tatil kaydını sil',
                    onPressed: () {
                      deleteHoliday(holiday);
                    },
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.red,
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class XMLExportPage extends StatefulWidget {
  const XMLExportPage({super.key});

  @override
  State<XMLExportPage> createState() => _XMLExportPageState();
}

class _XMLExportPageState extends State<XMLExportPage> {
  bool isDownloading = false;
  bool isLoadingBranches = true;
  String? branchErrorMessage;

  List<Map<String, String>> branches = [];

  String selectedBranchCode = 'ALL';

  DateTime startDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
 );

    DateTime endDate = DateTime.now();

   @override
  void initState() {
    super.initState();
    fetchBranches();
}
Future<void> fetchBranches() async {
  setState(() {
    isLoadingBranches = true;
    branchErrorMessage = null;
  });

  try {
    final response = await http
        .get(
          Uri.parse('${ApiConfig.baseUrl}/branches'),
        )
        .timeout(const Duration(seconds: 10));

    final dynamic decodedData = jsonDecode(response.body);

    final Map<String, dynamic> data =
        Map<String, dynamic>.from(decodedData);

    if (!mounted) return;

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['status'] == 'success') {
      final List<dynamic> branchList =
          List<dynamic>.from(data['branches'] ?? []);

      setState(() {
        branches = branchList.map((item) {
          final branch =
              Map<String, dynamic>.from(item);

          return {
            'code':
                branch['code']?.toString().trim() ?? '',
            'name':
                branch['name']?.toString().trim() ?? '',
          };
        }).toList();

        isLoadingBranches = false;
      });
    } else {
      setState(() {
        branchErrorMessage =
            data['message']?.toString() ??
            'Şubeler alınamadı.';
        isLoadingBranches = false;
      });
    }
  } catch (e) {
    if (!mounted) return;

    setState(() {
      branchErrorMessage =
          'Şube listesi alınamadı: $e';
      isLoadingBranches = false;
    });
  }
}
  String formatDateForApi(DateTime date) {
  final year = date.year.toString();

  final month = date.month
      .toString()
      .padLeft(2, '0');

  final day = date.day
      .toString()
      .padLeft(2, '0');

  return '$year-$month-$day';
}
  
  Future<void> pickStartDate() async {
  final DateTime? picked = await showDatePicker(
    context: context,
    initialDate: startDate,
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
  );

  if (picked == null) return;

  setState(() {
    startDate = picked;
  });
}

  Future<void> pickEndDate() async {
  final DateTime? picked = await showDatePicker(
    context: context,
    initialDate: endDate,
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
    helpText: 'Bitiş tarihini seçin',
    cancelText: 'İptal',
    confirmText: 'Tamam',
  );

  if (picked == null) {
    return;
  }

  setState(() {
    endDate = picked;

    
  });
}

  Future<void> downloadXML() async {
    if (startDate.isAfter(endDate)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
        'Başlangıç tarihi bitiş tarihinden sonra olamaz.',
      ),
      backgroundColor: Colors.red,
    ),
  );

       return;
}
    setState(() {
      isDownloading = true;
    });

    try {
      final startDateText =
         formatDateForApi(startDate);

      final endDateText =
         formatDateForApi(endDate);

      final downloadUrl =
        '${ApiConfig.baseUrl}/export-jhr-xml'
        '?branch_code=$selectedBranchCode'
        '&start_date=$startDateText'
        '&end_date=$endDateText';

      final anchor = html.AnchorElement(
        href: downloadUrl,
      )
        ..target = '_blank'
        ..download =
           'PDKS_${selectedBranchCode}_'
           '${formatDateForApi(startDate)}_'
           '${formatDateForApi(endDate)}.xml';

      html.document.body?.append(anchor);
      anchor.click();
      anchor.remove();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('XML indirme işlemi başlatıldı.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('XML indirilemedi: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isDownloading = false;
        });
      }
    }
  }

 
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'XML Aktar',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Seçilen aya ait puantaj XML dosyasını indirin.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 28),

          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Aktarım Dönemi',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 18),

                    if (isLoadingBranches)
  const Center(
    child: CircularProgressIndicator(),
  )
else if (branchErrorMessage != null)
  Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        branchErrorMessage!,
        style: const TextStyle(
          color: Colors.red,
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: fetchBranches,
        icon: const Icon(Icons.refresh),
        label: const Text("Tekrar Dene"),
      ),
    ],
  )
else
  DropdownButtonFormField<String>(
    initialValue: selectedBranchCode,
    decoration: const InputDecoration(
      labelText: "Şube",
      prefixIcon: Icon(Icons.apartment),
    ),
    items: [
      const DropdownMenuItem(
        value: "ALL",
        child: Text("Tüm Şubeler"),
      ),
      ...branches.map((branch) {
        return DropdownMenuItem(
          value: branch["code"],
          child: Text(
            "${branch["name"]} (${branch["code"]})",
          ),
        );
      }),
    ],
    onChanged: isDownloading
        ? null
        : (value) {
            if (value == null) return;

            setState(() {
              selectedBranchCode = value;
            });
          },
  ),

const SizedBox(height: 20),

                    const Text(
  'Tarih Aralığı',
  style: TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
  ),
),

const SizedBox(height: 12),

Row(
  children: [
    Expanded(
      child: OutlinedButton.icon(
        onPressed: isDownloading
            ? null
            : pickStartDate,
        icon: const Icon(
          Icons.calendar_today,
        ),
        label: Text(
          'Başlangıç: '
          '${startDate.day.toString().padLeft(2, '0')}.'
          '${startDate.month.toString().padLeft(2, '0')}.'
          '${startDate.year}',
        ),
      ),
    ),

    const SizedBox(width: 16),

    Expanded(
      child: OutlinedButton.icon(
        onPressed: isDownloading
            ? null
            : pickEndDate,
        icon: const Icon(
          Icons.event,
        ),
        label: Text(
          'Bitiş: '
          '${endDate.day.toString().padLeft(2, '0')}.'
          '${endDate.month.toString().padLeft(2, '0')}.'
          '${endDate.year}',
        ),
      ),
    ),
  ],
),

const SizedBox(height: 28),

                    const SizedBox(height: 28),

                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed:
                            isDownloading ? null : downloadXML,
                        icon: isDownloading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download),
                        label: Text(
                          isDownloading
                              ? 'Hazırlanıyor...'
                              : 'XML Dosyasını İndir',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AddEmployeePage extends StatefulWidget {
  final Employee? employee;

  const AddEmployeePage({
    super.key,
    this.employee,
  });

  bool get isEditMode => employee != null;

  @override
  State<AddEmployeePage> createState() =>
      _AddEmployeePageState();
}

class _AddEmployeePageState extends State<AddEmployeePage> {
  

  final formKey = GlobalKey<FormState>();

  final tcController = TextEditingController();
  final nameController = TextEditingController();
  final surnameController = TextEditingController();
  final passwordController = TextEditingController();
  final personCodeController = TextEditingController();
  final departmentIdController = TextEditingController();
  final branchIdController = TextEditingController();
  final deviceIdController = TextEditingController();

  bool isSaving = false;
  bool obscurePassword = true;
  String selectedRole = 'Personel';
  bool isActive = true;

  @override
void initState() {
  super.initState();

  final employee = widget.employee;

  if (employee != null) {
    nameController.text = employee.name;
    surnameController.text = employee.surname;
    tcController.text = employee.tckn;
    personCodeController.text = employee.personCode;
    deviceIdController.text = employee.deviceId;

    departmentIdController.text =
        employee.departmentId.toString();

    branchIdController.text =
        employee.branchId.toString();

    selectedRole =
     employee.role.trim().toLowerCase() == 'admin'
        ? 'Admin'
        : 'Personel';

    isActive = employee.isActive;
  }
}

  Future<void> saveEmployee() async {
  if (!formKey.currentState!.validate()) {
    return;
  }

  setState(() {
    isSaving = true;
  });

  try {
    final bool isEditMode = widget.employee != null;

    final uri = isEditMode
        ? Uri.parse(
            '${ApiConfig.baseUrl}/admin/update-employee',
          )
        : Uri.parse(
            '${ApiConfig.baseUrl}/create-user',
          );

    final Map<String, dynamic> body = {
      'ad': nameController.text.trim(),
      'soyad': surnameController.text.trim(),
      'tckn': tcController.text.trim(),
      'person_code': personCodeController.text.trim(),
      'department_id': int.parse(
        departmentIdController.text.trim(),
      ),
      'branch_id': int.parse(
        branchIdController.text.trim(),
      ),
      'role': selectedRole,
    };

    if (isEditMode) {
      body['employee_id'] = widget.employee!.id;
      body['aktif'] = isActive;
      body['device_id'] =
          deviceIdController.text.trim().isEmpty
             ? null
             : deviceIdController.text.trim();

      final newPassword =
          passwordController.text.trim();

      if (newPassword.isNotEmpty) {
        body['password'] = newPassword;
      }
    } else {
      body['admin_id'] = 1;
      body['password'] =
          passwordController.text.trim();
    }

    final response = isEditMode
        ? await http
            .put(
              uri,
              headers: {
                'Content-Type': 'application/json',
              },
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 10))
        : await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
              },
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 10));

    final dynamic decodedData =
        jsonDecode(response.body);

    final Map<String, dynamic> data =
        Map<String, dynamic>.from(decodedData);

    if (!mounted) return;

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['status'] == 'success') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            data['message']?.toString() ??
                (
                  isEditMode
                      ? 'Çalışan güncellendi.'
                      : 'Çalışan eklendi.'
                ),
          ),
          backgroundColor: Colors.green,
        ),
      );

      if (isEditMode) {
        Navigator.of(context).pop(true);
      } else {
        clearForm();
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            data['message']?.toString() ??
                'İşlem başarısız.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  } catch (e) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Sunucuya bağlanılamadı: $e',
        ),
        backgroundColor: Colors.red,
      ),
    );
  } finally {
    if (mounted) {
      setState(() {
        isSaving = false;
      });
    }
  }
}

  void clearForm() {
    tcController.clear();
    nameController.clear();
    surnameController.clear();
    passwordController.clear();
    personCodeController.clear();
    departmentIdController.clear();
    branchIdController.clear();

    setState(() {
      selectedRole = 'Personel';
    });
  }

  @override
  void dispose() {
    tcController.dispose();
    nameController.dispose();
    surnameController.dispose();
    passwordController.dispose();
    personCodeController.dispose();
    departmentIdController.dispose();
    branchIdController.dispose();
    deviceIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 950,
          ),
          child: Card(
            elevation: 2,
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.person_add_alt_1,
                          size: 36,
                          color: Colors.blue,
                        ),
                        SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isEditMode
                              ? 'Çalışanı Düzenle'
                              : 'Yeni Çalışan Ekle',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              widget.isEditMode
                               ? 'Çalışanın bilgilerini güncelleyin.'
                               : 'Çalışanın temel bilgilerini doldurun.',
                              style: TextStyle(
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),

                    Row(
                      children: [
                        Expanded(
                          child: buildTextField(
                            controller: nameController,
                            label: 'Ad',
                            icon: Icons.person_outline,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: buildTextField(
                            controller: surnameController,
                            label: 'Soyad',
                            icon: Icons.person_outline,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: buildTextField(
                            controller: tcController,
                            label: 'TC Kimlik No',
                            icon: Icons.badge_outlined,
                            keyboardType: TextInputType.number,
                            exactLength: 11,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: passwordController,
                            obscureText: obscurePassword,
                            validator: (value) {
                              if (widget.isEditMode) {
                                 return null;
                                }

                              return requiredValidator(value);
                             },
                            decoration: InputDecoration(
                              labelText: widget.isEditMode
                                  ? 'Yeni Şifre (Opsiyonel)'
                                 :'Şifre',
                              prefixIcon:
                                  const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: () {
                                  setState(() {
                                    obscurePassword =
                                        !obscurePassword;
                                  });
                                },
                                icon: Icon(
                                  obscurePassword
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: buildTextField(
                            controller: personCodeController,
                            label: 'Personel Kodu',
                            icon: Icons.numbers,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedRole,
                            decoration: const InputDecoration(
                              labelText: 'Rol',
                              prefixIcon:
                                  Icon(Icons.admin_panel_settings),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'Personel',
                                child: Text('Personel'),
                              ),
                              DropdownMenuItem(
                                value: 'BranchManager',
                                child: Text('Şube Müdürü'),
                              ),
                              DropdownMenuItem(
                                value: 'Admin',
                                child: Text('Admin'),
                              ),
                            ],
                            onChanged: (value) {
                              setState(() {
                                selectedRole =
                                    value ?? 'Personel';
                              });
                            },
                          ),
                        ),
                      ],
                    ),

                    if (widget.isEditMode) ...[
  const SizedBox(height: 18),

  Card(
    color: Colors.grey.shade50,
    elevation: 0,
    child: SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 6,
      ),
      title: const Text(
        'Çalışan Durumu',
        style: TextStyle(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        isActive
            ? 'Çalışan aktif durumda.'
            : 'Çalışan pasif durumda.',
      ),
      value: isActive,
      activeColor: Colors.green,
      onChanged: isSaving
          ? null
          : (value) {
              setState(() {
                isActive = value;
              });
            },
    ),
  ),
],

if (widget.isEditMode) ...[
  const SizedBox(height: 18),

  TextFormField(
    controller: deviceIdController,
    onChanged: (_) {
      setState(() {});
    },
    decoration: const InputDecoration(
      labelText: 'Device ID',
      prefixIcon: Icon(
        Icons.phone_android,
      ),
    ),
  ),

  const SizedBox(height: 10),

  SizedBox(
    width: double.infinity,
    height: 46,
    child: OutlinedButton.icon(
      onPressed: isSaving
          ? null
          : () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) {
                  return AlertDialog(
                    title: const Text(
                      'Cihaz Eşleşmesini Sıfırla',
                    ),
                    content: const Text(
                      'Kayıtlı Device ID temizlensin mi?\n\n'
                      'Çalışan yeni telefonundan ilk QR işlemini yaptığında cihaz yeniden eşleşecektir.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          Navigator.of(
                            dialogContext,
                          ).pop(false);
                        },
                        child: const Text('İptal'),
                      ),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(
                            dialogContext,
                          ).pop(true);
                        },
                        child: const Text('Sıfırla'),
                      ),
                    ],
                  );
                },
              );

              if (confirmed == true) {
                setState(() {
                  deviceIdController.clear();
                });

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Device ID temizlendi. Değişikliği kaydetmeyi unutmayın.',
                    ),
                    backgroundColor: Colors.orange,
                  ),
                );
              }
            },
      icon: const Icon(
        Icons.phonelink_erase,
        color: Colors.orange,
      ),
      label: const Text(
        'Cihaz Eşleşmesini Sıfırla',
      ),
    ),
  ),

  const SizedBox(height: 8),

  Text(
    deviceIdController.text.trim().isEmpty
        ? 'Cihaz eşleşmesi yok. Yeni telefondan ilk QR işleminde cihaz yeniden kaydedilir.'
        : 'Bu çalışan bir cihazla eşleştirilmiş durumda.',
    style: const TextStyle(
      color: Colors.grey,
      fontSize: 13,
    ),
  ),
],


                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: buildTextField(
                            controller: departmentIdController,
                            label: 'Departman ID',
                            icon: Icons.business_center_outlined,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: buildTextField(
                            controller: branchIdController,
                            label: 'Şube ID',
                            icon: Icons.apartment_outlined,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          onPressed: isSaving ? null : clearForm,
                          icon: const Icon(Icons.clear),
                          label: const Text('Temizle'),
                        ),
                        const SizedBox(width: 14),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed:
                                isSaving ? null : saveEmployee,
                            icon: isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.save),
                            label: Text(
                              isSaving
                                  ? 'Kaydediliyor...'
                                  : widget.isEditMode
                                     ? 'Değişiklikleri Kaydet'
                                     : 'Çalışanı Ekle',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    int? exactLength,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: exactLength,
      validator: (value) {
        final text = value?.trim() ?? '';

        if (text.isEmpty) {
          return '$label boş bırakılamaz.';
        }

        if (exactLength != null && text.length != exactLength) {
          return '$label $exactLength karakter olmalıdır.';
        }

        if (keyboardType == TextInputType.number &&
            int.tryParse(text) == null) {
          return 'Sadece sayı giriniz.';
        }

        return null;
      },
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        counterText: '',
      ),
    );
  }

  String? requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Bu alan boş bırakılamaz.';
    }

    return null;
  }
}
class HRReviewsPage extends StatefulWidget {
  const HRReviewsPage({super.key});

  @override
  State<HRReviewsPage> createState() => _HRReviewsPageState();
}

class _HRReviewsPageState extends State<HRReviewsPage> {
  bool isLoading = true;
  String? errorMessage;

  List<HRReviewRecord> records = [];

  @override
  void initState() {
    super.initState();
    fetchReviews();
  }

  Future<void> fetchReviews() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/hr/reviews',
            ),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData = jsonDecode(response.body);

      if (!mounted) return;

      if (decodedData is! Map<String, dynamic>) {
        setState(() {
          errorMessage = 'Sunucudan geçersiz cevap alındı.';
          isLoading = false;
        });
        return;
      }

      final data = decodedData;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final List<dynamic> recordList = List<dynamic>.from(
          data['records'] ??
              data['reviews'] ??
              data['data'] ??
              [],
        );

        setState(() {
          records = recordList
              .map(
                (item) => HRReviewRecord.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList();

          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage =
              data['message']?.toString() ??
              'İK inceleme kayıtları alınamadı.';

          isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucuya bağlanılamadı.\n$e';

        isLoading = false;
      });
    }
  }

  Future<void> openEditDialog(
    HRReviewRecord record,
  ) async {
    final bool? updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return HRReviewEditDialog(
          record: record,
        );
      },
    );

    if (updated == true) {
      await fetchReviews();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      'İK İncelemeleri',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Eksik veya hatalı giriş-çıkış kayıtlarını inceleyin.',
                      style: TextStyle(
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: isLoading
                    ? null
                    : fetchReviews,
                icon: const Icon(Icons.refresh),
                label: const Text('Yenile'),
              ),
            ],
          ),

          const SizedBox(height: 24),

          Expanded(
            child: Card(
              color: Colors.white,
              elevation: 1,
              child: buildContent(),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildContent() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: Colors.red,
                size: 50,
              ),
              const SizedBox(height: 12),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: fetchReviews,
                icon: const Icon(Icons.refresh),
                label: const Text('Tekrar Dene'),
              ),
            ],
          ),
        ),
      );
    }

    if (records.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: Colors.green,
            ),
            SizedBox(height: 16),
            Text(
              'İnceleme bekleyen kayıt bulunmuyor.',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Tüm giriş ve çıkış kayıtları güncel.',
              style: TextStyle(
                color: Colors.grey,
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(
            Colors.grey.shade100,
          ),
          columns: const [
            DataColumn(
              label: Text('Çalışan'),
            ),
            DataColumn(
              label: Text('Tarih'),
            ),
            DataColumn(
              label: Text('Giriş Saati'),
            ),
            DataColumn(
              label: Text('Çıkış Saati'),
            ),
            DataColumn(
              label: Text('Durum'),
            ),
            DataColumn(
              label: Text('İşlemler'),
            ),
            
          ],
          rows: records.map((record) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    record.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                DataCell(
                  Text(record.workDate),
                ),
                DataCell(
                  Text(
                    record.checkIn.isEmpty
                        ? '-'
                        : record.checkIn,
                  ),
                ),
                DataCell(
                  Text(
                    record.checkOut.isEmpty
                        ? '-'
                        : record.checkOut,
                  ),
                ),
                DataCell(
                  Chip(
                    avatar: const Icon(
                      Icons.warning_amber,
                      size: 17,
                      color: Colors.orange,
                    ),
                    label: const Text(
                      'İnceleme Bekliyor',
                    ),
                    backgroundColor:
                        Colors.orange.shade50,
                  ),
                ),
                DataCell(
                  ElevatedButton.icon(
                    onPressed: () {
                      openEditDialog(record);
                    },
                    icon: const Icon(
                      Icons.edit,
                      size: 18,
                    ),
                    label: const Text('Düzenle'),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class HRReviewEditDialog extends StatefulWidget {
  final HRReviewRecord record;

  const HRReviewEditDialog({
    super.key,
    required this.record,
  });

  @override
  State<HRReviewEditDialog> createState() =>
      _HRReviewEditDialogState();
}

class _HRReviewEditDialogState
    extends State<HRReviewEditDialog> {
  late TimeOfDay checkInTime;
  late TimeOfDay checkOutTime;

  bool isSaving = false;

  @override
  void initState() {
    super.initState();

    checkInTime = parseTime(
      widget.record.checkIn,
      const TimeOfDay(hour: 8, minute: 0),
    );

    checkOutTime = parseTime(
      widget.record.checkOut,
      const TimeOfDay(hour: 17, minute: 0),
    );
  }

  TimeOfDay parseTime(
    String value,
    TimeOfDay defaultValue,
  ) {
    if (value.trim().isEmpty || value == '-') {
      return defaultValue;
    }

    try {
      final timePart = value.contains('T')
          ? value.split('T').last
          : value.contains(' ')
              ? value.split(' ').last
              : value;

      final parts = timePart.split(':');

      if (parts.length < 2) {
        return defaultValue;
      }

      return TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      );
    } catch (_) {
      return defaultValue;
    }
  }

  String formatTime(TimeOfDay time) {
    final hour = time.hour
        .toString()
        .padLeft(2, '0');

    final minute = time.minute
        .toString()
        .padLeft(2, '0');

    return '$hour:$minute';
  }

  Future<void> selectCheckInTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: checkInTime,
      helpText: 'Giriş saatini seçin',
      cancelText: 'İptal',
      confirmText: 'Tamam',
    );

    if (selected != null) {
      setState(() {
        checkInTime = selected;
      });
    }
  }

  Future<void> selectCheckOutTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: checkOutTime,
      helpText: 'Çıkış saatini seçin',
      cancelText: 'İptal',
      confirmText: 'Tamam',
    );

    if (selected != null) {
      setState(() {
        checkOutTime = selected;
      });
    }
  }

  Future<void> saveReview() async {
    final checkIn = formatTime(checkInTime);
    final checkOut = formatTime(checkOutTime);

    final checkInMinutes =
        checkInTime.hour * 60 + checkInTime.minute;

    final checkOutMinutes =
        checkOutTime.hour * 60 + checkOutTime.minute;

    if (checkOutMinutes <= checkInMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Çıkış saati giriş saatinden sonra olmalıdır.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final response = await http
          .post(
            Uri.parse(
              '${ApiConfig.baseUrl}/hr/update-review',
            ),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'id': widget.record.id,
              'checkIn': checkIn,
              'checkOut': checkOut,

              // Web panelde giriş sistemi eklenince
              // gerçek admin ID kullanılacak.
              'editedBy': 1,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          decodedData is Map<String, dynamic>
              ? decodedData
              : {};

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
                  'Kayıt başarıyla güncellendi.',
            ),
            backgroundColor: Colors.green,
          ),
        );

        Navigator.of(context).pop(true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
                  'Kayıt güncellenemedi.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sunucuya bağlanılamadı: $e',
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(
            Icons.edit_calendar_outlined,
            color: Colors.blue,
          ),
          SizedBox(width: 10),
          Text('Puantaj Kaydını Düzenle'),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius:
                    BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.record.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Çalışma tarihi: ${widget.record.workDate}',
                    style: const TextStyle(
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            const Text(
              'Giriş Saati',
              style: TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),

            InkWell(
              onTap: isSaving
                  ? null
                  : selectCheckInTime,
              borderRadius:
                  BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  prefixIcon:
                      Icon(Icons.login),
                  suffixIcon:
                      Icon(Icons.schedule),
                ),
                child: Text(
                  formatTime(checkInTime),
                  style: const TextStyle(
                    fontSize: 17,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 18),

            const Text(
              'Çıkış Saati',
              style: TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),

            InkWell(
              onTap: isSaving
                  ? null
                  : selectCheckOutTime,
              borderRadius:
                  BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  prefixIcon:
                      Icon(Icons.logout),
                  suffixIcon:
                      Icon(Icons.schedule),
                ),
                child: Text(
                  formatTime(checkOutTime),
                  style: const TextStyle(
                    fontSize: 17,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSaving
              ? null
              : () {
                  Navigator.of(context).pop(false);
                },
          child: const Text('İptal'),
        ),
        ElevatedButton.icon(
          onPressed: isSaving
              ? null
              : saveReview,
          icon: isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.save),
          label: Text(
            isSaving
                ? 'Kaydediliyor...'
                : 'Kaydet',
          ),
        ),
      ],
    );
  }
}
class AttendanceMovementsPage extends StatefulWidget {
  const AttendanceMovementsPage({super.key});

  @override
  State<AttendanceMovementsPage> createState() =>
      _AttendanceMovementsPageState();
}

class _AttendanceMovementsPageState
    extends State<AttendanceMovementsPage> {
  bool isLoading = true;
  String? errorMessage;

  final TextEditingController searchController =
      TextEditingController();

  DateTime? startDate;
  DateTime? endDate;

  String selectedBranchCode = 'ALL';
  String selectedMovementType = 'ALL';

  List<Map<String, String>> branches = [];
  List<AttendanceMovementRecord> records = [];

  @override
  void initState() {
    super.initState();
    fetchBranches();
    fetchMovements();
  }

  Future<void> fetchBranches() async {
    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/branches'),
      );

      final data = jsonDecode(response.body);

      if (data['status'] == 'success') {
        final List<dynamic> list =
            data['branches'] ?? [];

        if (!mounted) return;

        setState(() {
          branches = list.map((item) {
            return {
              'code':
                  item['code']?.toString().trim() ?? '',
              'name':
                  item['name']?.toString().trim() ?? '',
            };
          }).toList();
        });
      }
    } catch (_) {}
  }

  String formatDateForApi(DateTime date) {
    final year = date.year.toString();

    final month =
        date.month.toString().padLeft(2, '0');

    final day =
        date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  Future<void> fetchMovements() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final queryParameters = <String, String>{};

      if (startDate != null) {
        queryParameters['start_date'] =
            formatDateForApi(startDate!);
      }

      if (endDate != null) {
        queryParameters['end_date'] =
            formatDateForApi(endDate!);
      }

      if (selectedBranchCode != 'ALL') {
        queryParameters['branch_code'] =
            selectedBranchCode;
      }

      if (selectedMovementType != 'ALL') {
        queryParameters['movement_type'] =
            selectedMovementType;
      }

      if (searchController.text.trim().isNotEmpty) {
        queryParameters['search'] =
            searchController.text.trim();
      }

      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/admin/attendance-movements',
      ).replace(
        queryParameters: queryParameters,
      );

      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final List<dynamic> list =
            data['records'] ?? [];

        setState(() {
          records = list
              .map(
                (item) =>
                    AttendanceMovementRecord.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList();

          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage =
              data['message']?.toString() ??
              'Hareketler alınamadı.';

          isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucuya bağlanılamadı: $e';

        isLoading = false;
      });
    }
  }

  Future<void> selectStartDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: startDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (selected != null) {
      setState(() {
        startDate = selected;
      });
    }
  }

  Future<void> selectEndDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: endDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (selected != null) {
      setState(() {
        endDate = selected;
      });
    }
  }

  void clearFilters() {
    setState(() {
      searchController.clear();
      startDate = null;
      endDate = null;
      selectedBranchCode = 'ALL';
      selectedMovementType = 'ALL';
    });

    fetchMovements();
  }

  String displayDate(DateTime? date) {
    if (date == null) {
      return 'Seçilmedi';
    }

    final day =
        date.day.toString().padLeft(2, '0');

    final month =
        date.month.toString().padLeft(2, '0');

    return '$day.$month.${date.year}';
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Giriş Çıkışlar',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tüm personel hareketlerini görüntüleyin ve filtreleyin.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 24),

          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: searchController,
                          decoration:
                              const InputDecoration(
                            labelText:
                                'Ad, soyad veya TC ara',
                            prefixIcon:
                                Icon(Icons.search),
                          ),
                          onSubmitted: (_) {
                            fetchMovements();
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child:
                            DropdownButtonFormField<String>(
                          initialValue:
                              selectedBranchCode,
                          decoration:
                              const InputDecoration(
                            labelText: 'Şube',
                            prefixIcon:
                                Icon(Icons.apartment),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'ALL',
                              child:
                                  Text('Tüm Şubeler'),
                            ),
                            ...branches.map((branch) {
                              return DropdownMenuItem(
                                value: branch['code'],
                                child: Text(
                                  '${branch['name']} (${branch['code']})',
                                ),
                              );
                            }),
                          ],
                          onChanged: (value) {
                            setState(() {
                              selectedBranchCode =
                                  value ?? 'ALL';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child:
                            DropdownButtonFormField<String>(
                          initialValue:
                              selectedMovementType,
                          decoration:
                              const InputDecoration(
                            labelText: 'Hareket',
                            prefixIcon:
                                Icon(Icons.swap_vert),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'ALL',
                              child: Text('Tümü'),
                            ),
                            DropdownMenuItem(
                              value: 'CheckIn',
                              child: Text('Giriş'),
                            ),
                            DropdownMenuItem(
                              value: 'CheckOut',
                              child: Text('Çıkış'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() {
                              selectedMovementType =
                                  value ?? 'ALL';
                            });
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: selectStartDate,
                          icon: const Icon(
                            Icons.date_range,
                          ),
                          label: Text(
                            'Başlangıç: ${displayDate(startDate)}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: selectEndDate,
                          icon: const Icon(
                            Icons.event,
                          ),
                          label: Text(
                            'Bitiş: ${displayDate(endDate)}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      ElevatedButton.icon(
                        onPressed: fetchMovements,
                        icon: const Icon(
                          Icons.filter_alt,
                        ),
                        label:
                            const Text('Filtrele'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: clearFilters,
                        icon: const Icon(
                          Icons.clear,
                        ),
                        label:
                            const Text('Temizle'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          Expanded(
            child: Card(
              color: Colors.white,
              child: isLoading
                  ? const Center(
                      child:
                          CircularProgressIndicator(),
                    )
                  : errorMessage != null
                      ? Center(
                          child: Text(
                            errorMessage!,
                            style:
                                const TextStyle(
                              color: Colors.red,
                            ),
                          ),
                        )
                      : records.isEmpty
                          ? const Center(
                              child: Text(
                                'Kayıt bulunamadı.',
                              ),
                            )
                          : SingleChildScrollView(
                              scrollDirection:
                                  Axis.horizontal,
                              child:
                                  SingleChildScrollView(
                                child: DataTable(
                                  columns: const [
                                    DataColumn(
                                      label:
                                          Text('Ad Soyad'),
                                    ),
                                    DataColumn(
                                      label: Text(
                                        'TC Kimlik No',
                                      ),
                                    ),
                                    DataColumn(
                                      label:
                                          Text('Şube'),
                                    ),
                                    DataColumn(
                                      label:
                                          Text('Tarih'),
                                    ),
                                    DataColumn(
                                      label:
                                          Text('Saat'),
                                    ),
                                    DataColumn(
                                      label:
                                          Text('Hareket'),
                                    ),
                                  ],
                                  rows: records.map(
                                    (record) {
                                      final isCheckIn =
                                          record
                                                  .movementType ==
                                              'CheckIn';

                                      return DataRow(
                                        cells: [
                                          DataCell(
                                            Text(
                                              record.name,
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              record.tckn,
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              '${record.branchName} (${record.branchCode})',
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              record.workDate,
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              record
                                                  .movementTime,
                                            ),
                                          ),
                                          DataCell(
                                            Chip(
                                              label: Text(
                                                isCheckIn
                                                    ? 'Giriş'
                                                    : 'Çıkış',
                                              ),
                                              backgroundColor:
                                                  isCheckIn
                                                      ? Colors
                                                          .green
                                                          .shade50
                                                      : Colors
                                                          .red
                                                          .shade50,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ).toList(),
                                ),
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }
}
class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key});

  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  

  final searchController = TextEditingController();

  bool isLoading = true;
  String? errorMessage;

  List<Employee> employees = [];
  List<Employee> filteredEmployees = [];

  Future<void> openEmployeeEditPage(
  Employee employee,
) async {
  final bool? updated =
      await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Çalışanı Düzenle',
            ),
          ),
          body: AddEmployeePage(
            employee: employee,
          ),
        );
      },
    ),
  );

  if (updated == true) {
    await fetchEmployees();
  }
}


  @override
  void initState() {
    super.initState();
    fetchEmployees();
  }

  Future<void> fetchEmployees() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/admin/employees'),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData = jsonDecode(response.body);
      final Map<String, dynamic> data =
          Map<String, dynamic>.from(decodedData);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['status'] == 'success') {
        final List<dynamic> records =
            data['employees'] ?? data['records'] ?? [];

        final loadedEmployees = records
            .map(
              (item) => Employee.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList();

        setState(() {
          employees = loadedEmployees;
          filteredEmployees = loadedEmployees;
          isLoading = false;
        });

        filterEmployees(searchController.text);
      } else {
        setState(() {
          errorMessage =
              data['message']?.toString() ??
                  'Çalışanlar alınamadı.';
          isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Çalışan listesi alınamadı. '
            '/admin/employees endpointini kontrol edin.\n$e';
        isLoading = false;
      });
    }
  }

  void filterEmployees(String query) {
    final normalizedQuery = query.trim().toLowerCase();

    setState(() {
      if (normalizedQuery.isEmpty) {
        filteredEmployees = List<Employee>.from(employees);
        return;
      }

      filteredEmployees = employees.where((employee) {
        final searchableText = [
          employee.fullName,
          employee.tckn,
          employee.department,
          employee.branch,
          employee.role,
        ].join(' ').toLowerCase();

        return searchableText.contains(normalizedQuery);
      }).toList();
    });
  }



  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Çalışanlar',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Çalışanları görüntüleyin ve arama yapın.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: searchController,
                  onChanged: filterEmployees,
                  decoration: InputDecoration(
                    hintText:
                        'Ad, TC, şube veya departman ara...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon:
                        searchController.text.isNotEmpty
                            ? IconButton(
                                onPressed: () {
                                  searchController.clear();
                                  filterEmployees('');
                                },
                                icon: const Icon(Icons.clear),
                              )
                            : null,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: fetchEmployees,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Yenile'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          Expanded(
            child: Card(
              color: Colors.white,
              child: isLoading
                  ? const Center(
                      child: CircularProgressIndicator(),
                    )
                  : errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.red,
                              ),
                            ),
                          ),
                        )
                      : filteredEmployees.isEmpty
                          ? const Center(
                              child: Text(
                                'Aramaya uygun çalışan bulunamadı.',
                              ),
                            )
                          : SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SingleChildScrollView(
                                child: DataTable(
                                  columns: const [
                                    DataColumn(
                                      label: Text('Ad Soyad'),
                                    ),
                                    DataColumn(
                                      label: Text('TC Kimlik No'),
                                    ),
                                    DataColumn(
                                      label: Text('Departman'),
                                    ),
                                    DataColumn(
                                      label: Text('Şube'),
                                    ),
                                    DataColumn(
                                      label: Text('Rol'),
                                    ),
                                    DataColumn(
                                      label: Text('Durum'),
                                    ),
                                    DataColumn(
                                      label: Text('İşlemler'),
                                  ),
                                  ],
                                  rows: filteredEmployees.map(
                                    (employee) {
                                      return DataRow(
                                        cells: [
                                          DataCell(
                                            Text(employee.fullName),
                                          ),
                                          DataCell(
                                            Text(employee.tckn),
                                          ),
                                          DataCell(
                                            Text(employee.department),
                                          ),
                                          DataCell(
                                            Text(employee.branch),
                                          ),
                                          DataCell(
                                            Text(employee.role=="BranchManager"
                                              ? "Şube Müdürü"
                                              : employee.role == "Personel" 
                                                   ? "Personel"
                                                   : employee.role == "Admin"
                                                        ? "Admin"
                                                        : employee.role,),
                                          ),
                                          DataCell(
                                            Chip(
                                              label: Text(
                                                employee.isActive
                                                    ? 'Aktif'
                                                    : 'Pasif',
                                              ),
                                              backgroundColor:
                                                  employee.isActive
                                                      ? Colors
                                                          .green
                                                          .shade50
                                                      : Colors
                                                          .red
                                                          .shade50,
                                            ),
                                          ),
                                          DataCell(
                                            IconButton(
                                              tooltip: 'Çalışanı düzenle',
                                              onPressed: () {
                                                openEmployeeEditPage(employee);
                                              },
                                              icon: const Icon(
                                                Icons.edit,
                                                color: Colors.blue,
    ),
  ),
),
                                        ],
                                      );
                                    },
                                  ).toList(),
                                ),
                              ),
                            ),
            ),
          ),
        ],
      ),
    );
  }
}
class HRReviewRecord {
  final int id;
  final String name;
  final String workDate;
  final String checkIn;
  final String checkOut;

  const HRReviewRecord({
    required this.id,
    required this.name,
    required this.workDate,
    required this.checkIn,
    required this.checkOut,
  });

  factory HRReviewRecord.fromJson(
    Map<String, dynamic> json,
  ) {
    return HRReviewRecord(
      id: int.tryParse(
            (
              json['id'] ??
              json['Id'] ??
              json['attendance_id'] ??
              0
            ).toString(),
          ) ??
          0,

      name: (
        json['name'] ??
        json['full_name'] ??
        json['adSoyad'] ??
        json['AdSoyad'] ??
        '-'
      ).toString(),

      workDate: (
        json['date'] ??
        json['workDate'] ??
        json['work_date'] ??
        json['WorkDate'] ??
        '-'
      ).toString(),

      checkIn: (
        json['checkIn'] ??
        json['check_in'] ??
        json['FirstCheckIn'] ??
        ''
      ).toString(),

      checkOut: (
        json['checkOut'] ??
        json['check_out'] ??
        json['LastCheckOut'] ??
        ''
      ).toString(),
    );
  }
}

class Employee {
  final int id;
  final String name;
  final String surname;
  final String tckn;
  final String personCode;
  final int departmentId;
  final String department;
  final int branchId;
  final String branch;
  final String branchCode;
  final String role;
  final bool isActive;
  final bool hasDevice;
  final String deviceId;

  const Employee({
    required this.id,
    required this.name,
    required this.surname,
    required this.tckn,
    required this.personCode,
    required this.departmentId,
    required this.department,
    required this.branchId,
    required this.branch,
    required this.branchCode,
    required this.role,
    required this.isActive,
    required this.hasDevice,
    required this.deviceId,
  });

  String get fullName => '$name $surname'.trim();

  factory Employee.fromJson(
    Map<String, dynamic> json,
  ) {
    return Employee(
      id: int.tryParse(
            (json['id'] ?? json['Id'] ?? 0).toString(),
          ) ??
          0,
      name: (
        json['name'] ??
        json['ad'] ??
        json['Ad'] ??
        ''
      ).toString(),
      surname: (
        json['surname'] ??
        json['soyad'] ??
        json['Soyad'] ??
        ''
      ).toString(),
      tckn: (
        json['tckn'] ??
        json['TCKimlikNo'] ??
        ''
      ).toString(),
      personCode: (
        json['person_code'] ??
        json['PersonCode'] ??
        ''
      ).toString(),
      departmentId: int.tryParse(
            (
              json['department_id'] ??
              json['DepartmentId'] ??
              0
            ).toString(),
          ) ??
          0,
      department: (
        json['department'] ??
        json['department_name'] ??
        '-'
      ).toString(),
      branchId: int.tryParse(
            (
              json['branch_id'] ??
              json['BranchId'] ??
              0
            ).toString(),
          ) ??
          0,
      branch: (
        json['branch'] ??
        json['branch_name'] ??
        '-'
      ).toString(),
      branchCode: (
        json['branch_code'] ??
        json['BranchCode'] ??
        '-'
      ).toString(),
      role: (
        json['role'] ??
        json['Role'] ??
        'Personel'
      ).toString(),
      isActive: parseBool(
        json['is_active'] ??
        json['active'] ??
        json['Aktif'] ??
        true,
      ),
      hasDevice: parseBool(
        json['has_device'] ?? false,
      ),
      deviceId: (
        json['device_id'] ??
        json['DeviceId'] ??
        ''
      ).toString()
    );
  }

  static bool parseBool(dynamic value) {
    if (value is bool) {
      return value;
    }

    if (value is int) {
      return value == 1;
    }

    final text = value.toString().toLowerCase();

    return text == 'true' ||
        text == '1' ||
        text == 'aktif';
  }
}
class AttendanceMovementRecord {
  final int id;
  final String name;
  final String tckn;
  final String branchName;
  final String branchCode;
  final String movementType;
  final String movementTime;
  final String workDate;

  const AttendanceMovementRecord({
    required this.id,
    required this.name,
    required this.tckn,
    required this.branchName,
    required this.branchCode,
    required this.movementType,
    required this.movementTime,
    required this.workDate,
  });

  factory AttendanceMovementRecord.fromJson(
    Map<String, dynamic> json,
  ) {
    return AttendanceMovementRecord(
      id: int.tryParse(
            json['id']?.toString() ?? '0',
          ) ??
          0,
      name: json['name']?.toString() ?? '-',
      tckn: json['tckn']?.toString() ?? '-',
      branchName:
          json['branch_name']?.toString() ?? '-',
      branchCode:
          json['branch_code']?.toString() ?? '-',
      movementType:
          json['movement_type']?.toString() ?? '',
      movementTime:
          json['movement_time']?.toString() ?? '-',
      workDate:
          json['work_date']?.toString() ?? '-',
    );
  }
}

class HolidayRecord {
  final int id;
  final String holidayDate;
  final String holidayName;
  final String holidayType;
  final bool isHalfDay;
  final int? branchId;
  final String branchName;
  final String branchCode;

  const HolidayRecord({
    required this.id,
    required this.holidayDate,
    required this.holidayName,
    required this.holidayType,
    required this.isHalfDay,
    required this.branchId,
    required this.branchName,
    required this.branchCode,
  });

  factory HolidayRecord.fromJson(
    Map<String, dynamic> json,
  ) {
    return HolidayRecord(
      id: int.tryParse(
            json['id']?.toString() ?? '0',
          ) ??
          0,
      holidayDate:
          json['holiday_date']?.toString() ?? '',
      holidayName:
          json['holiday_name']?.toString() ?? '',
      holidayType:
          json['holiday_type']?.toString() ?? '',
      isHalfDay: json['is_half_day'] == true ||
          json['is_half_day'] == 1,
      branchId: json['branch_id'] == null
          ? null
          : int.tryParse(
              json['branch_id'].toString(),
            ),
      branchName:
          json['branch_name']?.toString() ??
              'Tüm Şubeler',
      branchCode:
          json['branch_code']?.toString() ?? 'ALL',
    );
  }
}