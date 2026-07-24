import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class DefaultSchedule {
  final int? id;
  final int userId;
  final String employeeName;
  final int? branchId;
  final String branchName;
  final String? startDate;
  final String? endDate;
  final String startTime;
  final String endTime;
  final int breakMinutes;
  final List<String> workingDays;
  final bool? isActive;
  final bool hasSchedule;

  const DefaultSchedule({
    required this.id,
    required this.userId,
    required this.employeeName,
    required this.branchId,
    required this.branchName,
    required this.startDate,
    required this.endDate,
    required this.startTime,
    required this.endTime,
    required this.breakMinutes,
    required this.workingDays,
    required this.isActive,
    required this.hasSchedule,
  });

  factory DefaultSchedule.fromJson(
    Map<String, dynamic> json,
  ) {
    bool? parsedIsActive;

    if (json['is_active'] == null) {
      parsedIsActive = null;
    } else {
      parsedIsActive =
          json['is_active'] == true ||
          json['is_active'] == 1 ||
          json['is_active']
                  ?.toString()
                  .toLowerCase() ==
              'true';
    }

    return DefaultSchedule(
      id: json['id'] == null
          ? null
          : int.tryParse(
              json['id'].toString(),
            ),

      userId:
          int.tryParse(
            json['user_id']?.toString() ?? '',
          ) ??
          0,

      employeeName:
          json['employee_name']?.toString() ??
          '-',

      branchId: json['branch_id'] == null
          ? null
          : int.tryParse(
              json['branch_id'].toString(),
            ),

      branchName:
          json['branch_name']?.toString() ??
          '-',

      startDate:
          json['start_date']?.toString(),

      endDate:
          json['end_date']?.toString(),

      startTime:
          json['start_time']?.toString() ??
          '-',

      endTime:
          json['end_time']?.toString() ??
          '-',

      breakMinutes:
          int.tryParse(
            json['break_minutes']
                    ?.toString() ??
                '0',
          ) ??
          0,

      workingDays:
          json['working_days'] is List
          ? (json['working_days'] as List)
                .map(
                  (day) => day.toString(),
                )
                .toList()
          : <String>[],

      isActive: parsedIsActive,

      hasSchedule:
          json['has_schedule'] == true ||
          json['has_schedule'] == 1 ||
          json['has_schedule']
                  ?.toString()
                  .toLowerCase() ==
              'true',
    );
  }
}

class DefaultSchedulePage extends StatefulWidget {
  final int userId;
  final bool isBranchManager;

  const DefaultSchedulePage({
    super.key,
    required this.userId,
    required this.isBranchManager,
  });

  @override
  State<DefaultSchedulePage> createState() =>
      _DefaultSchedulePageState();
}

class _DefaultSchedulePageState extends State<DefaultSchedulePage> {
  final TextEditingController searchController =
      TextEditingController();

  bool isLoading = true;
  String? errorMessage;
  int? selectedBranchId;

  List<DefaultSchedule> schedules = [];

  @override
  void initState() {
    super.initState();
    fetchSchedules();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> fetchSchedules() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/schedule/defaults',
      ).replace(
        queryParameters: {
          'user_id': widget.userId.toString(),
        },
      );

      final response = await http
          .get(uri)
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

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        setState(() {
          errorMessage =
              decodedData['detail']?.toString() ??
              decodedData['message']?.toString() ??
              'Sunucu hatası oluştu.';
          isLoading = false;
        });
        return;
      }

      if (decodedData['status'] != 'success') {
        setState(() {
          errorMessage =
              decodedData['message']?.toString() ??
              'Normal çalışma kayıtları alınamadı.';
          isLoading = false;
        });
        return;
      }

      final dynamic schedulesData = decodedData['schedules'];

      if (schedulesData is! List) {
        setState(() {
          errorMessage =
              'Çalışma planı listesi geçersiz formatta.';
          isLoading = false;
        });
        return;
      }

      final loadedSchedules = schedulesData
          .whereType<Map>()
          .map(
            (item) => DefaultSchedule.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();

      setState(() {
        schedules = loadedSchedules;
        isLoading = false;
      });
    } on FormatException {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucu geçerli JSON cevabı vermedi.';
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Normal çalışma kayıtları alınamadı: $error';
        isLoading = false;
      });
    }
  }

  List<MapEntry<int, String>> get branchOptions {
    final branches = <int, String>{};

    for (final schedule in schedules) {
      if (schedule.branchId != null) {
        branches[schedule.branchId!] = schedule.branchName;
      }
    }

    final result = branches.entries.toList();

    result.sort(
      (a, b) => a.value
          .toLowerCase()
          .compareTo(b.value.toLowerCase()),
    );

    return result;
  }

  List<DefaultSchedule> get filteredSchedules {
    final query =
        searchController.text.trim().toLowerCase();

    return schedules.where((schedule) {
      final matchesSearch = query.isEmpty ||
          schedule.employeeName
              .toLowerCase()
              .contains(query) ||
          schedule.branchName
              .toLowerCase()
              .contains(query);

      final matchesBranch = selectedBranchId == null ||
          schedule.branchId == selectedBranchId;

      return matchesSearch && matchesBranch;
    }).toList();
  }

  DateTime? parseDate(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return DateTime.tryParse(value);
  }

  TimeOfDay parseTime(
    String value, {
    required TimeOfDay fallback,
  }) {
    final parts = value.split(':');

    if (parts.length < 2) {
      return fallback;
    }

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return fallback;
    }

    return TimeOfDay(
      hour: hour,
      minute: minute,
    );
  }

  String dateToApiFormat(DateTime value) {
    final year = value.year.toString();
    final month =
        value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  String timeToApiFormat(TimeOfDay value) {
    final hour =
        value.hour.toString().padLeft(2, '0');
    final minute =
        value.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  String formatDate(String? value) {
    if (value == null || value.trim().isEmpty) {
      return '-';
    }

    final parsedDate = DateTime.tryParse(value);

    if (parsedDate == null) {
      return value;
    }

    final day =
        parsedDate.day.toString().padLeft(2, '0');
    final month =
        parsedDate.month.toString().padLeft(2, '0');

    return '$day.$month.${parsedDate.year}';
  }

  String formatDateValue(DateTime? value) {
    if (value == null) {
      return 'Seçilmedi';
    }

    final day = value.day.toString().padLeft(2, '0');
    final month =
        value.month.toString().padLeft(2, '0');

    return '$day.$month.${value.year}';
  }

  String formatDateRange(DefaultSchedule schedule) {
    final start = formatDate(schedule.startDate);

    final end = schedule.endDate == null ||
            schedule.endDate!.trim().isEmpty
        ? 'Süresiz'
        : formatDate(schedule.endDate);

    return '$start - $end';
  }

  String shortDayName(String day) {
    const names = {
      'Pazartesi': 'Pzt',
      'Salı': 'Sal',
      'Çarşamba': 'Çar',
      'Perşembe': 'Per',
      'Cuma': 'Cum',
      'Cumartesi': 'Cmt',
      'Pazar': 'Paz',
    };

    return names[day] ?? day;
  }

  void showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isError ? Colors.red.shade700 : null,
        ),
      );
  }

  Future<bool> updateSchedule({
    required DefaultSchedule schedule,
    required DateTime startDate,
    required DateTime? endDate,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required int breakMinutes,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse(
              '${ApiConfig.baseUrl}/schedule/default',
            ),
            headers: const {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'user_id': widget.userId,
              'schedule_id': schedule.id,
              'start_date': dateToApiFormat(startDate),
              'end_date': endDate == null
                  ? null
                  : dateToApiFormat(endDate),
              'start_time': timeToApiFormat(startTime),
              'end_time': timeToApiFormat(endTime),
              'break_minutes': breakMinutes,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decodedData =
          jsonDecode(response.body);

      if (!mounted) return false;

      if (decodedData is! Map<String, dynamic>) {
        showMessage(
          'Sunucudan geçersiz cevap alındı.',
          isError: true,
        );
        return false;
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        showMessage(
          decodedData['detail']?.toString() ??
              decodedData['message']?.toString() ??
              'Güncelleme sırasında sunucu hatası oluştu.',
          isError: true,
        );
        return false;
      }

      if (decodedData['status'] != 'success') {
        showMessage(
          decodedData['message']?.toString() ??
              'Normal çalışma planı güncellenemedi.',
          isError: true,
        );
        return false;
      }

      showMessage(
        decodedData['message']?.toString() ??
            'Normal çalışma planı güncellendi.',
      );

      await fetchSchedules();
      return true;
    } on FormatException {
      if (!mounted) return false;

      showMessage(
        'Sunucu geçerli JSON cevabı vermedi.',
        isError: true,
      );
      return false;
    } catch (error) {
      if (!mounted) return false;

      showMessage(
        'Güncelleme başarısız: $error',
        isError: true,
      );
      return false;
    }
  }
  Future<bool> createSchedule({
  required DefaultSchedule schedule,
  required DateTime startDate,
  required DateTime? endDate,
  required TimeOfDay startTime,
  required TimeOfDay endTime,
  required int breakMinutes,
}) async {
  try {
    final response = await http
        .post(
          Uri.parse(
            '${ApiConfig.baseUrl}/schedule/default',
          ),
          headers: const {
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'user_id': widget.userId,
            'employee_id': schedule.userId,
            'start_date': dateToApiFormat(startDate),
            'end_date': endDate == null
                ? null
                : dateToApiFormat(endDate),
            'start_time': timeToApiFormat(startTime),
            'end_time': timeToApiFormat(endTime),
            'break_minutes': breakMinutes,
            'monday': true,
            'tuesday': true,
            'wednesday': true,
            'thursday': true,
            'friday': true,
            'saturday': true,
            'sunday': false,
          }),
        )
        .timeout(const Duration(seconds: 10));

    final dynamic decodedData = jsonDecode(response.body);

    if (!mounted) return false;

    if (decodedData is! Map<String, dynamic>) {
      showMessage(
        'Sunucudan geçersiz cevap alındı.',
        isError: true,
      );
      return false;
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      showMessage(
        decodedData['detail']?.toString() ??
            decodedData['message']?.toString() ??
            'Plan oluşturulurken sunucu hatası oluştu.',
        isError: true,
      );
      return false;
    }

    if (decodedData['status'] != 'success') {
      showMessage(
        decodedData['message']?.toString() ??
            'Normal çalışma planı oluşturulamadı.',
        isError: true,
      );
      return false;
    }

    showMessage(
      decodedData['message']?.toString() ??
          'Normal çalışma planı oluşturuldu.',
    );

    await fetchSchedules();
    return true;
  } on FormatException {
    if (!mounted) return false;

    showMessage(
      'Sunucu geçerli JSON cevabı vermedi.',
      isError: true,
    );
    return false;
  } catch (error) {
    if (!mounted) return false;

    showMessage(
      'Plan oluşturma başarısız: $error',
      isError: true,
    );
    return false;
  }
}

  Future<void> openEditDialog(
    DefaultSchedule schedule,
  ) async {
    DateTime startDate =
        parseDate(schedule.startDate) ?? DateTime.now();

    DateTime? endDate =
        parseDate(schedule.endDate);

    TimeOfDay startTime = parseTime(
      schedule.startTime,
      fallback: const TimeOfDay(
        hour: 8,
        minute: 0,
      ),
    );

    TimeOfDay endTime = parseTime(
      schedule.endTime,
      fallback: const TimeOfDay(
        hour: 17,
        minute: 0,
      ),
    );

    bool isUnlimited = endDate == null;
    bool isSaving = false;

    final breakController = TextEditingController(
      text: schedule.breakMinutes.toString(),
    );

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (
            context,
            setDialogState,
          ) {
            Future<void> selectStartDate() async {
              final selected = await showDatePicker(
                context: context,
                initialDate: startDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );

              if (selected == null) return;

              setDialogState(() {
                startDate = selected;

                if (endDate != null &&
                    endDate!.isBefore(startDate)) {
                  endDate = startDate;
                }
              });
            }

            Future<void> selectEndDate() async {
              final selected = await showDatePicker(
                context: context,
                initialDate: endDate ?? startDate,
                firstDate: startDate,
                lastDate: DateTime(2100),
              );

              if (selected == null) return;

              setDialogState(() {
                endDate = selected;
                isUnlimited = false;
              });
            }

            Future<void> selectStartTime() async {
              final selected = await showTimePicker(
                context: context,
                initialTime: startTime,
              );

              if (selected == null) return;

              setDialogState(() {
                startTime = selected;
              });
            }

            Future<void> selectEndTime() async {
              final selected = await showTimePicker(
                context: context,
                initialTime: endTime,
              );

              if (selected == null) return;

              setDialogState(() {
                endTime = selected;
              });
            }

            Future<void> saveChanges() async {
              final breakMinutes = int.tryParse(
                breakController.text.trim(),
              );

              if (breakMinutes == null ||
                  breakMinutes < 0) {
                showMessage(
                  'Mola süresi geçerli bir sayı olmalıdır.',
                  isError: true,
                );
                return;
              }

              if (!isUnlimited &&
                  endDate != null &&
                  endDate!.isBefore(startDate)) {
                showMessage(
                  'Bitiş tarihi başlangıç tarihinden önce olamaz.',
                  isError: true,
                );
                return;
              }

              if (startTime.hour == endTime.hour &&
                  startTime.minute ==
                      endTime.minute) {
                showMessage(
                  'Giriş ve çıkış saatleri aynı olamaz.',
                  isError: true,
                );
                return;
              }

              setDialogState(() {
                isSaving = true;
              });

              final success = schedule.hasSchedule
              ? await updateSchedule(
                 schedule: schedule,
                 startDate: startDate,
                 endDate: isUnlimited ? null : endDate,
                 startTime: startTime,
                 endTime: endTime,
                 breakMinutes: breakMinutes,
      )
              : await createSchedule(
                 schedule: schedule,
                 startDate: startDate,
                 endDate: isUnlimited ? null : endDate,
                 startTime: startTime,
                 endTime: endTime,
                 breakMinutes: breakMinutes,
                );

              if (!dialogContext.mounted) return;

              if (success) {
                Navigator.of(dialogContext).pop();
              } else {
                setDialogState(() {
                  isSaving = false;
                });
              }
            }

            return AlertDialog(
              title: Text(
                schedule.hasSchedule
                   ? 'Normal Çalışma Planını Düzenle'
                   : 'Normal Çalışma Planı Oluştur',
              ),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding:
                            const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFFF5F7FA),
                          borderRadius:
                              BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              child: Icon(
                                Icons.person_outline,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment
                                        .start,
                                children: [
                                  Text(
                                    schedule.employeeName,
                                    style:
                                        const TextStyle(
                                      fontSize: 16,
                                      fontWeight:
                                          FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    schedule.branchName,
                                    style:
                                        const TextStyle(
                                      color:
                                          Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _pickerBox(
                            label: 'Başlangıç Tarihi',
                            value:
                                formatDateValue(startDate),
                            icon: Icons
                                .calendar_today_outlined,
                            onTap: isSaving
                                ? null
                                : selectStartDate,
                          ),
                          _pickerBox(
                            label: 'Bitiş Tarihi',
                            value: isUnlimited
                                ? 'Süresiz'
                                : formatDateValue(
                                    endDate,
                                  ),
                            icon:
                                Icons.event_outlined,
                            onTap:
                                isSaving || isUnlimited
                                    ? null
                                    : selectEndDate,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity:
                            ListTileControlAffinity.leading,
                        title: const Text('Süresiz'),
                        value: isUnlimited,
                        onChanged: isSaving
                            ? null
                            : (value) {
                                setDialogState(() {
                                  isUnlimited =
                                      value ?? false;

                                  if (isUnlimited) {
                                    endDate = null;
                                  } else {
                                    endDate ??= startDate;
                                  }
                                });
                              },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _pickerBox(
                            label: 'Giriş Saati',
                            value: timeToApiFormat(
                              startTime,
                            ),
                            icon: Icons.login,
                            onTap: isSaving
                                ? null
                                : selectStartTime,
                          ),
                          _pickerBox(
                            label: 'Çıkış Saati',
                            value: timeToApiFormat(
                              endTime,
                            ),
                            icon: Icons.logout,
                            onTap: isSaving
                                ? null
                                : selectEndTime,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: breakController,
                        enabled: !isSaving,
                        keyboardType:
                            TextInputType.number,
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Mola Süresi (dakika)',
                          prefixIcon:
                              Icon(Icons.coffee_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Normal çalışma planında geçerli olacak çalışma günlerini belirleyebilirsiniz. Geçici vardiya atamaları bu planın üzerine uygulanır.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _workingDaysWrap(
                        schedule.workingDays,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () {
                          Navigator.of(dialogContext)
                              .pop();
                        },
                  child: const Text('İptal'),
                ),
                FilledButton.icon(
                  onPressed:
                      isSaving ? null : saveChanges,
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child:
                              CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    isSaving
                        ? 'Kaydediliyor...'
                        : 'Kaydet',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    breakController.dispose();
  }

  Widget _pickerBox({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      width: 250,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            border: const OutlineInputBorder(),
            enabled: onTap != null,
          ),
          child: Text(value),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleSchedules = filteredSchedules;

    return Scaffold(
      backgroundColor:
          const Color(0xFFF5F7FA),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 20),
            _buildFilters(),
            const SizedBox(height: 20),
            Expanded(
              child:
                  _buildContent(visibleSchedules),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                'Normal Çalışma Planları',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Personellere atanmış normal çalışma saatlerini görüntüleyin ve düzenleyin.',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed:
              isLoading ? null : fetchSchedules,
          tooltip: 'Yenile',
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      crossAxisAlignment:
          WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 380,
          child: TextField(
            controller: searchController,
            onChanged: (_) {
              setState(() {});
            },
            decoration: InputDecoration(
              hintText: 'Personel veya şube ara',
              prefixIcon:
                  const Icon(Icons.search),
              suffixIcon:
                  searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            searchController.clear();
                            setState(() {});
                          },
                          icon:
                              const Icon(Icons.clear),
                        ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius:
                    BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (!widget.isBranchManager)
          SizedBox(
            width: 240,
            child: DropdownButtonFormField<int?>(
              initialValue: selectedBranchId,
              decoration: InputDecoration(
                labelText: 'Şube',
                prefixIcon: const Icon(
                  Icons.apartment_outlined,
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Tüm Şubeler'),
                ),
                ...branchOptions.map(
                  (branch) =>
                      DropdownMenuItem<int?>(
                    value: branch.key,
                    child: Text(branch.value),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  selectedBranchId = value;
                });
              },
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius:
                BorderRadius.circular(12),
          ),
          child: Text(
            '${filteredSchedules.length} kayıt',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

 Widget _buildContent(
  List<DefaultSchedule> visibleSchedules,
) {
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
            size: 48,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 12),
          Text(
            errorMessage!,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: fetchSchedules,
            icon: const Icon(Icons.refresh),
            label: const Text('Tekrar Dene'),
          ),
        ],
      ),
    );
  }

  if (schedules.isEmpty) {
    return const Center(
      child: Text(
        'Henüz atanmış normal çalışma planı bulunmuyor.',
        style: TextStyle(
          fontSize: 16,
          color: Colors.black54,
        ),
      ),
    );
  }

  if (visibleSchedules.isEmpty) {
    return const Center(
      child: Text(
        'Filtrelerle eşleşen kayıt bulunamadı.',
        style: TextStyle(
          fontSize: 16,
          color: Colors.black54,
        ),
      ),
    );
  }

  return Card(
    elevation: 0,
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    ),
    clipBehavior: Clip.antiAlias,
    child: LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
            ),
            child: SingleChildScrollView(
              child: DataTable(
                headingRowHeight: 54,
                dataRowMinHeight: 64,
                dataRowMaxHeight: 78,
                horizontalMargin: 20,
                columnSpacing: 28,
                headingRowColor:
                    WidgetStateProperty.all(
                  const Color(0xFFF1F3F6),
                ),
                columns: const [
                  DataColumn(
                    label: Text('Personel'),
                  ),
                  DataColumn(
                    label: Text('Şube'),
                  ),
                  DataColumn(
                    label: Text('Geçerlilik'),
                  ),
                  DataColumn(
                    label: Text('Giriş'),
                  ),
                  DataColumn(
                    label: Text('Çıkış'),
                  ),
                  DataColumn(
                    label: Text('Mola'),
                  ),
                  DataColumn(
                    label: Text('Çalışma Günleri'),
                  ),
                  DataColumn(
                    label: Text('Durum'),
                  ),
                  DataColumn(
                    label: Text('İşlem'),
                  ),
                ],
                rows: visibleSchedules
                    .map(_buildDataRow)
                    .toList(),
              ),
            ),
          ),
        );
      },
    ),
  );
}
  DataRow _buildDataRow(
    DefaultSchedule schedule,
  ) {
    return DataRow(
      color: WidgetStateProperty.resolveWith(
        (states) {
          if (states.contains(
            WidgetState.hovered,
          )) {
            return const Color(0xFFF8FAFC);
          }

          return null;
        },
      ),
      cells: [
        DataCell(
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor:
                    const Color(0xFFE8EEF9),
                child: Text(
                  schedule.employeeName
                          .trim()
                          .isEmpty
                      ? '?'
                      : schedule.employeeName
                          .trim()[0]
                          .toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                schedule.employeeName,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        DataCell(
          Text(schedule.branchName),
        ),
        DataCell(
          Text(formatDateRange(schedule)),
        ),
        DataCell(
          _timeBadge(
            schedule.startTime,
            Icons.login,
          ),
        ),
        DataCell(
          _timeBadge(
            schedule.endTime,
            Icons.logout,
          ),
        ),
        DataCell(
          Text('${schedule.breakMinutes} dk'),
        ),
        DataCell(
          _workingDaysWrap(
            schedule.workingDays,
          ),
        ),
        DataCell(
          _statusChip(
            isActive: schedule.isActive,
            hasSchedule: schedule.hasSchedule,
            ),
        ),
        DataCell(
          IconButton(
            tooltip: 'Düzenle',
            onPressed: () {
              openEditDialog(schedule);
            },
            icon: const Icon(
              Icons.edit_outlined,
            ),
          ),
        ),
      ],
    );
  }

  Widget _timeBadge(
    String value,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FA),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _workingDaysWrap(
    List<String> days,
  ) {
    if (days.isEmpty) {
      return const Text('-');
    }

    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: days.map((day) {
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF3F8),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            shortDayName(day),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _statusChip({
  required bool? isActive,
  required bool hasSchedule,
}) {
  late final Color backgroundColor;
  late final Color borderColor;
  late final Color textColor;
  late final String statusText;

  if (!hasSchedule) {
    backgroundColor = Colors.grey.shade100;
    borderColor = Colors.grey.shade300;
    textColor = Colors.grey.shade800;
    statusText = 'Plan Yok';
  } else if (isActive == true) {
    backgroundColor = Colors.green.shade50;
    borderColor = Colors.green.shade200;
    textColor = Colors.green.shade800;
    statusText = 'Aktif';
  } else {
    backgroundColor = Colors.red.shade50;
    borderColor = Colors.red.shade200;
    textColor = Colors.red.shade800;
    statusText = 'Pasif';
  }

  return Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 6,
    ),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: borderColor,
      ),
    ),
    child: Text(
      statusText,
      style: TextStyle(
        color: textColor,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );
}}