import 'dart:convert';
import 'api_config.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class SchedulePage extends StatefulWidget {
  final int userId;
  final String role;

  const SchedulePage({
    super.key,
    required this.userId,
    required this.role,
  });

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  final String baseUrl = ApiConfig.baseUrl;

  int? selectedBranchId;

  bool isLoadingEmployees = true;
  bool isLoadingBranches = false;
  bool isSaving = false;
  bool get canFilterBranches {
   final role = widget.role.trim().toLowerCase();

   return role == 'admin' || role == 'hr';
}

  String? errorMessage;
  String? branchErrorMessage;

  List<ScheduleEmployee> employees = [];
  List<ScheduleBranch> branches = [];

  final Set<int> selectedEmployeeIds = {};

  DateTime? startDate;
  DateTime? endDate;

  TimeOfDay? startTime;
  TimeOfDay? endTime;

  final TextEditingController breakMinutesController =
      TextEditingController(text: '60');

  final TextEditingController descriptionController =
      TextEditingController();

  @override
  void initState() {
    super.initState();

    if (canFilterBranches) {
      fetchBranches();
  }

    fetchEmployees();
}
  @override
  void dispose() {
    breakMinutesController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> fetchBranches() async {
  setState(() {
    isLoadingBranches = true;
    branchErrorMessage = null;
  });

  try {
    final response = await http
        .get(
          Uri.parse('${ApiConfig.baseUrl}/branches')
        )
        .timeout(const Duration(seconds: 15));

    final dynamic decoded = jsonDecode(response.body);

    if (!mounted) return;

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      setState(() {
        branchErrorMessage = 'Şubeler alınamadı.';
        isLoadingBranches = false;
      });

      return;
    }

    List<dynamic> branchData = [];

    if (decoded is List) {
      branchData = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final dynamic receivedBranches =
          decoded['branches'] ?? decoded['data'] ?? [];

      if (receivedBranches is List) {
        branchData = receivedBranches;
      } else {
        setState(() {
          branchErrorMessage =
              'Şube listesi geçersiz formatta geldi.';
          isLoadingBranches = false;
        });

        return;
      }

      if (decoded['status'] != null &&
          decoded['status'] != 'success') {
        setState(() {
          branchErrorMessage =
              decoded['message']?.toString() ??
              'Şubeler alınamadı.';

          isLoadingBranches = false;
        });

        return;
      }
    } else {
      setState(() {
        branchErrorMessage =
            'Sunucudan geçersiz şube cevabı alındı.';
        isLoadingBranches = false;
      });

      return;
    }

    final loadedBranches = branchData
        .whereType<Map<String, dynamic>>()
        .map(ScheduleBranch.fromJson)
        .where((branch) => branch.id > 0)
        .toList();

    loadedBranches.sort(
      (a, b) => a.name.toLowerCase().compareTo(
        b.name.toLowerCase(),
      ),
    );

    setState(() {
      branches = loadedBranches;
      isLoadingBranches = false;
    });
  } catch (e) {
    if (!mounted) return;

    setState(() {
      branchErrorMessage =
          'Şubeler alınırken bağlantı hatası oluştu: $e';

      isLoadingBranches = false;
    });
  }
}

  Future<void> fetchEmployees() async {
  setState(() {
    isLoadingEmployees = true;
    errorMessage = null;
  });

  try {
    final queryParameters = <String, String>{
      'user_id': widget.userId.toString(),
    };

    // Admin veya İK bir şube seçmişse backend'e gönder.
    if (canFilterBranches && selectedBranchId != null &&
    selectedBranchId! >0) {
      queryParameters['branch_id'] =
          selectedBranchId.toString();
    }

    final uri = Uri.parse(
      '${ApiConfig.baseUrl}/schedule/employees',
    ).replace(
       queryParameters: queryParameters,
    );

    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 15));

    final dynamic decoded = jsonDecode(response.body);

    if (!mounted) return;

    if (decoded is! Map<String, dynamic>) {
      setState(() {
        errorMessage =
            'Sunucudan geçersiz cevap alındı.';

        isLoadingEmployees = false;
      });

      return;
    }

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded['status'] == 'success') {
      final dynamic employeeData =
          decoded['employees'] ?? decoded['data'] ?? [];

      if (employeeData is! List) {
        setState(() {
          errorMessage =
              'Personel listesi geçersiz formatta geldi.';

          isLoadingEmployees = false;
        });

        return;
      }

      setState(() {
        employees = employeeData
            .whereType<Map<String, dynamic>>()
            .map(ScheduleEmployee.fromJson)
            .where((employee) => employee.id > 0)
            .toList();

        selectedEmployeeIds.clear();
        isLoadingEmployees = false;
      });
    } else {
      setState(() {
        errorMessage =
            decoded['message']?.toString() ??
            'Personeller alınamadı.';

        isLoadingEmployees = false;
      });
    }
  } on FormatException {
    if (!mounted) return;

    setState(() {
      errorMessage =
          'Sunucudan JSON formatında cevap alınamadı.';

      isLoadingEmployees = false;
    });
  } catch (e) {
    if (!mounted) return;

    setState(() {
      errorMessage =
          'Sunucuya bağlanılamadı: $e';

      isLoadingEmployees = false;
    });
  }
}
  Future<void> selectStartDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: startDate ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );

    if (selectedDate == null) return;

    setState(() {
      startDate = selectedDate;

      if (endDate != null && endDate!.isBefore(selectedDate)) {
        endDate = selectedDate;
      }
    });
  }

  Future<void> selectEndDate() async {
    final firstAllowedDate = startDate ?? DateTime.now();

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: endDate ?? firstAllowedDate,
      firstDate: firstAllowedDate,
      lastDate: DateTime(2035),
    );

    if (selectedDate == null) return;

    setState(() {
      endDate = selectedDate;
    });
  }

  Future<void> selectStartTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime:
          startTime ??
          const TimeOfDay(
            hour: 8,
            minute: 30,
          ),
    );

    if (selected == null) return;

    setState(() {
      startTime = selected;
    });
  }

  Future<void> selectEndTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime:
          endTime ??
          const TimeOfDay(
            hour: 18,
            minute: 0,
          ),
    );

    if (selected == null) return;

    setState(() {
      endTime = selected;
    });
  }

  Future<void> saveSchedule() async {
    FocusScope.of(context).unfocus();

    if (selectedEmployeeIds.isEmpty) {
      showMessage('En az bir personel seçmelisiniz.', isError: true);
      return;
    }

    if (startDate == null || endDate == null) {
      showMessage(
        'Başlangıç ve bitiş tarihlerini seçmelisiniz.',
        isError: true,
      );
      return;
    }

    if (startTime == null || endTime == null) {
      showMessage(
        'Giriş ve çıkış saatlerini seçmelisiniz.',
        isError: true,
      );
      return;
    }

    if (endDate!.isBefore(startDate!)) {
      showMessage(
        'Bitiş tarihi başlangıç tarihinden önce olamaz.',
        isError: true,
      );
      return;
    }

    final breakMinutes =
        int.tryParse(breakMinutesController.text.trim());

    if (breakMinutes == null || breakMinutes < 0) {
      showMessage(
        'Mola süresi geçerli bir sayı olmalıdır.',
        isError: true,
      );
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/schedule'),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'user_id': widget.userId,
              'role': widget.role,
              'employee_ids': selectedEmployeeIds.toList(),
              'start_date': formatDateForApi(startDate!),
              'end_date': formatDateForApi(endDate!),
              'start_time': formatTimeForApi(startTime!),
              'end_time': formatTimeForApi(endTime!),
              'break_minutes': breakMinutes,
              'description':
                  descriptionController.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      final dynamic decoded = jsonDecode(response.body);

      if (!mounted) return;

      if (decoded is! Map<String, dynamic>) {
        showMessage(
          'Sunucudan geçersiz cevap alındı.',
          isError: true,
        );

        setState(() {
          isSaving = false;
        });
        return;
      }

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded['status'] == 'success') {
        showMessage(
          decoded['message']?.toString() ??
              'Vardiya başarıyla atandı.',
        );

        setState(() {
          selectedEmployeeIds.clear();
          startDate = null;
          endDate = null;
          startTime = null;
          endTime = null;
          breakMinutesController.text = '60';
          descriptionController.clear();
          isSaving = false;
        });
      } else {
        showMessage(
          decoded['message']?.toString() ??
              'Vardiya kaydedilemedi.',
          isError: true,
        );

        setState(() {
          isSaving = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      showMessage(
        'Sunucuya bağlanılamadı: $e',
        isError: true,
      );
    }
  }

  String formatDateForApi(DateTime date) {
    final year = date.year.toString();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  String formatDateForDisplay(DateTime? date) {
    if (date == null) {
      return 'Tarih seçiniz';
    }

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();

    return '$day.$month.$year';
  }

  String formatTimeForApi(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');

    return '$hour:$minute:00';
  }

  String formatTimeForDisplay(TimeOfDay? time) {
    if (time == null) {
      return 'Saat seçiniz';
    }

    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  void showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  void toggleSelectAll(bool? selected) {
    setState(() {
      if (selected == true) {
        selectedEmployeeIds.addAll(
          employees.map((employee) => employee.id),
        );
      } else {
        selectedEmployeeIds.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool areAllSelected =
        employees.isNotEmpty &&
        selectedEmployeeIds.length == employees.length;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Vardiya Yönetimi'),
      ),
      body: isLoadingEmployees
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 60,
                      color: Colors.red.shade700,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      errorMessage!,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: fetchEmployees,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tekrar Dene'),
                    ),
                  ],
                ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final bool isWide =
                    constraints.maxWidth >= 950;

if (isWide) {
  final double availableWidth =
      constraints.maxWidth - 48;

  final double leftWidth =
      (availableWidth - 24) * 4 / 9;

  final double rightWidth =
      (availableWidth - 24) * 5 / 9;

  return SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: leftWidth,
          child: employeeSelectionCard(
            areAllSelected,
          ),
        ),
        const SizedBox(width: 24),
        SizedBox(
          width: rightWidth,
          child: scheduleFormCard(),
        ),
      ],
    ),
  );
}

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      employeeSelectionCard(
                        areAllSelected,
                      ),
                      const SizedBox(height: 16),
                      scheduleFormCard(),
                    ],
                  ),
                );
              },
            ),
    );
  }
  Widget branchFilter() {
  if (!canFilterBranches) {
    return const SizedBox.shrink();
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<int?>(
  value: selectedBranchId,
  isExpanded: true,
  decoration: const InputDecoration(
    labelText: 'Şubeye Göre Filtrele',
    prefixIcon: Icon(Icons.business_outlined),
    border: OutlineInputBorder(),
  ),
  items: [
    const DropdownMenuItem<int?>(
      value: null,
      child: Text(
        'Tüm Şubeler',
        overflow: TextOverflow.ellipsis,
      ),
    ),
    ...branches.map(
      (branch) => DropdownMenuItem<int?>(
        value: branch.id,
        child: Text(
          branch.name,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ),
  ],
  onChanged: isLoadingBranches
      ? null
      : (branchId) {
          setState(() {
            selectedBranchId = branchId;
            selectedEmployeeIds.clear();
          });

          fetchEmployees();
        },
),

      if (isLoadingBranches) ...[
        const SizedBox(height: 10),
        const LinearProgressIndicator(),
      ],

      if (branchErrorMessage != null) ...[
        const SizedBox(height: 10),
        Wrap(
         spacing: 8,
         runSpacing: 8,
         crossAxisAlignment: WrapCrossAlignment.center,
         children: [
           Icon(
             Icons.warning_amber_rounded,
             color: Colors.orange.shade800,
      ),
           Text(
             branchErrorMessage!,
             style: TextStyle(
               color: Colors.orange.shade900,
        ),
      ),
            TextButton(
             onPressed: fetchBranches,
             child: const Text('Tekrar Dene'),
      ),
    ],
  ),
],

      const SizedBox(height: 14),
      const Divider(),
    ],
  );
}

  Widget employeeSelectionCard(bool areAllSelected) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.groups),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Personel Seçimi',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${selectedEmployeeIds.length} seçili',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            branchFilter(),
            CheckboxListTile(
              value: areAllSelected,
              tristate:
                  selectedEmployeeIds.isNotEmpty &&
                  !areAllSelected,
              onChanged: toggleSelectAll,
              controlAffinity:
                  ListTileControlAffinity.leading,
              title: const Text(
                'Tüm personelleri seç',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
              contentPadding: EdgeInsets.zero,
            ),
            const Divider(),

            if (employees.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.person_off_outlined,
                      size: 50,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Bu şubede personel bulunamadı.',
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                height: 450,
                child: ListView.separated(
                  itemCount: employees.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final employee = employees[index];

                    final bool isSelected =
                        selectedEmployeeIds.contains(
                          employee.id,
                        );

                    return CheckboxListTile(
                      value: isSelected,
                      controlAffinity:
                          ListTileControlAffinity.leading,
                      contentPadding:
                          const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                      onChanged: (selected) {
                        setState(() {
                          if (selected == true) {
                            selectedEmployeeIds.add(
                              employee.id,
                            );
                          } else {
                            selectedEmployeeIds.remove(
                              employee.id,
                            );
                          }
                        });
                      },
                      title: Text(
                        employee.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (employee.personCode.isNotEmpty)
                            'Kod: ${employee.personCode}',
                          if (employee.departmentName.isNotEmpty)
                            employee.departmentName,
                          if (employee.branchName.isNotEmpty)
                            employee.branchName,
                        ].join(' • '),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget scheduleFormCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.calendar_month),
                SizedBox(width: 10),
                Text(
                  'Vardiya Bilgileri',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 16),
            Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Row(
      children: [
        Expanded(
          child: fieldButton(
            width: double.infinity,
            label: 'Başlangıç Tarihi',
            value: formatDateForDisplay(startDate),
            icon: Icons.date_range,
            onPressed: selectStartDate,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: fieldButton(
            width: double.infinity,
            label: 'Bitiş Tarihi',
            value: formatDateForDisplay(endDate),
            icon: Icons.event,
            onPressed: selectEndDate,
          ),
        ),
      ],
    ),
    const SizedBox(height: 16),
    Row(
      children: [
        Expanded(
          child: fieldButton(
            width: double.infinity,
            label: 'Giriş Saati',
            value: formatTimeForDisplay(startTime),
            icon: Icons.login,
            onPressed: selectStartTime,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: fieldButton(
            width: double.infinity,
            label: 'Çıkış Saati',
            value: formatTimeForDisplay(endTime),
            icon: Icons.logout,
            onPressed: selectEndTime,
          ),
        ),
      ],
    ),
  ],
),
            const SizedBox(height: 20),
            TextField(
              controller: breakMinutesController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Mola Süresi',
                hintText: 'Örnek: 60',
                suffixText: 'dakika',
                prefixIcon: Icon(Icons.coffee),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Açıklama',
                hintText:
                    'Örnek: Temmuz ayı gündüz vardiyası',
                prefixIcon: Icon(Icons.description),
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed:
                    isSaving ? null : saveSchedule,
                icon: isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.save),
                label: Text(
                  isSaving
                      ? 'Kaydediliyor...'
                      : 'Vardiya Ata',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget fieldButton({
    required double width,
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            border: const OutlineInputBorder(),
          ),
          child: Text(value),
        ),
      ),
    );
  }
}

class ScheduleEmployee {
  final int id;
  final String name;
  final String personCode;
  final String departmentName;
  final String branchName;

  const ScheduleEmployee({
    required this.id,
    required this.name,
    required this.personCode,
    required this.departmentName,
    required this.branchName,
  });

  factory ScheduleEmployee.fromJson(
    Map<String, dynamic> json,
  ) {
    return ScheduleEmployee(
      id: int.tryParse(
            (json['id'] ??
                    json['user_id'] ??
                    json['Id'] ??
                    0)
                .toString(),
          ) ??
          0,
      name: (json['name'] ??
              json['full_name'] ??
              json['Name'] ??
              'İsimsiz Personel')
          .toString(),
      personCode: (json['person_code'] ??
              json['personCode'] ??
              json['PersonCode'] ??
              '')
          .toString(),
      departmentName:
          (json['department_name'] ??
                  json['departmentName'] ??
                  json['DepartmentName'] ??
                  '')
              .toString(),
      branchName: (json['branch_name'] ??
              json['branchName'] ??
              json['BranchName'] ??
              '')
          .toString(),
    );
  }
}
class ScheduleBranch {
  final int id;
  final String name;

  const ScheduleBranch({
    required this.id,
    required this.name,
  });

  factory ScheduleBranch.fromJson(
    Map<String, dynamic> json,
  ) {
    final dynamic rawId =
        json['id'] ??
        json['branch_id'] ??
        json['branchId'] ??
        json['Id'];

    final dynamic rawName =
        json['name'] ??
        json['branch_name'] ??
        json['branchName'] ??
        json['BranchName'];

    return ScheduleBranch(
      id: int.tryParse(
            rawId?.toString() ?? '0',
          ) ??
          0,
      name: rawName?.toString().trim().isNotEmpty == true
          ? rawName.toString().trim()
          : 'İsimsiz Şube',
    );
  }
}