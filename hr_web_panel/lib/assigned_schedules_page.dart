import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class AssignedSchedulesPage extends StatefulWidget {
  final int userId;
  final String role;

  const AssignedSchedulesPage({
    super.key,
    required this.userId,
    required this.role,
  });

  @override
  State<AssignedSchedulesPage> createState() =>
      _AssignedSchedulesPageState();
}

class _AssignedSchedulesPageState
    extends State<AssignedSchedulesPage> {
  bool isLoading = true;
  String? errorMessage;

  List<AssignedSchedule> schedules = [];

  final TextEditingController searchController =
      TextEditingController();

  String selectedStatus = 'Tümü';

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
        '${ApiConfig.baseUrl}/schedule/list',
      ).replace(
        queryParameters: {
          'user_id': widget.userId.toString(),
        },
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
          isLoading = false;
        });
        return;
      }

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded['status'] == 'success') {
        final dynamic scheduleData =
            decoded['schedules'] ?? [];

        if (scheduleData is! List) {
          setState(() {
            errorMessage =
                'Vardiya listesi geçersiz formatta geldi.';
            isLoading = false;
          });
          return;
        }

        setState(() {
          schedules = scheduleData
              .whereType<Map<String, dynamic>>()
              .map(AssignedSchedule.fromJson)
              .toList();

          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage =
              decoded['message']?.toString() ??
              'Vardiyalar alınamadı.';

          isLoading = false;
        });
      }
    } on FormatException {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucudan JSON formatında cevap alınamadı.';
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Sunucuya bağlanılamadı: $e';
        isLoading = false;
      });
    }
  }

  List<AssignedSchedule> get filteredSchedules {
    final searchText =
        searchController.text.trim().toLowerCase();

    return schedules.where((schedule) {
      final matchesSearch =
          searchText.isEmpty ||
          schedule.employeeName
              .toLowerCase()
              .contains(searchText) ||
          schedule.branchName
              .toLowerCase()
              .contains(searchText) ||
          schedule.description
              .toLowerCase()
              .contains(searchText);

      final matchesStatus =
          selectedStatus == 'Tümü' ||
          (selectedStatus == 'Aktif' &&
              schedule.isActive) ||
          (selectedStatus == 'Pasif' &&
              !schedule.isActive);

      return matchesSearch && matchesStatus;
    }).toList();
  }

  String formatDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) {
      return '-';
    }

    final date = DateTime.tryParse(rawDate);

    if (date == null) {
      return rawDate;
    }

    final day =
        date.day.toString().padLeft(2, '0');

    final month =
        date.month.toString().padLeft(2, '0');

    return '$day.$month.${date.year}';
  }

  DateTime? parseDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) {
      return null;
    }

    return DateTime.tryParse(rawDate);
  }

  TimeOfDay? parseTime(String rawTime) {
    final normalized = rawTime.trim();

    if (normalized.isEmpty || normalized == '-') {
      return null;
    }

    final parts = normalized.split(':');

    if (parts.length < 2) {
      return null;
    }

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) {
      return null;
    }

    return TimeOfDay(
      hour: hour,
      minute: minute,
    );
  }

  String formatDateForApi(DateTime date) {
    final year = date.year.toString();

    final month =
        date.month.toString().padLeft(2, '0');

    final day =
        date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  String formatTimeForApi(TimeOfDay time) {
    final hour =
        time.hour.toString().padLeft(2, '0');

    final minute =
        time.minute.toString().padLeft(2, '0');

    return '$hour:$minute:00';
  }

  Future<void> showEditDialog(
    AssignedSchedule schedule,
  ) async {
    DateTime? startDate =
        parseDate(schedule.startDate);

    DateTime? endDate =
        parseDate(schedule.endDate);

    TimeOfDay? startTime =
        parseTime(schedule.startTime);

    TimeOfDay? endTime =
        parseTime(schedule.endTime);

    final breakController =
        TextEditingController(
      text: schedule.breakMinutes.toString(),
    );

    final descriptionController =
        TextEditingController(
      text: schedule.description,
    );

    bool isActive = schedule.isActive;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> selectStartDate() async {
              final result = await showDatePicker(
                context: context,
                initialDate:
                    startDate ?? DateTime.now(),
                firstDate: DateTime(2024),
                lastDate: DateTime(2035),
              );

              if (result == null) return;

              setDialogState(() {
                startDate = result;

                if (endDate != null &&
                    endDate!.isBefore(result)) {
                  endDate = result;
                }
              });
            }

            Future<void> selectEndDate() async {
              final firstDate =
                  startDate ?? DateTime.now();

              final result = await showDatePicker(
                context: context,
                initialDate:
                    endDate ?? firstDate,
                firstDate: firstDate,
                lastDate: DateTime(2035),
              );

              if (result == null) return;

              setDialogState(() {
                endDate = result;
              });
            }

            Future<void> selectStartTime() async {
              final result = await showTimePicker(
                context: context,
                initialTime:
                    startTime ??
                    const TimeOfDay(
                      hour: 8,
                      minute: 0,
                    ),
              );

              if (result == null) return;

              setDialogState(() {
                startTime = result;
              });
            }

            Future<void> selectEndTime() async {
              final result = await showTimePicker(
                context: context,
                initialTime:
                    endTime ??
                    const TimeOfDay(
                      hour: 17,
                      minute: 0,
                    ),
              );

              if (result == null) return;

              setDialogState(() {
                endTime = result;
              });
            }

            return AlertDialog(
              title: Text(
                '${schedule.employeeName} Vardiyasını Düzenle',
              ),
              content: SizedBox(
                width: 600,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  selectStartDate,
                              icon: const Icon(
                                Icons.date_range,
                              ),
                              label: Text(
                                startDate == null
                                    ? 'Başlangıç Tarihi'
                                    : formatDate(
                                        formatDateForApi(
                                          startDate!,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: selectEndDate,
                              icon: const Icon(
                                Icons.event,
                              ),
                              label: Text(
                                endDate == null
                                    ? 'Bitiş Tarihi'
                                    : formatDate(
                                        formatDateForApi(
                                          endDate!,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  selectStartTime,
                              icon: const Icon(
                                Icons.login,
                              ),
                              label: Text(
                                startTime == null
                                    ? 'Giriş Saati'
                                    : startTime!
                                        .format(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: selectEndTime,
                              icon: const Icon(
                                Icons.logout,
                              ),
                              label: Text(
                                endTime == null
                                    ? 'Çıkış Saati'
                                    : endTime!
                                        .format(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: breakController,
                        keyboardType:
                            TextInputType.number,
                        decoration:
                            const InputDecoration(
                          labelText: 'Mola Süresi',
                          suffixText: 'dakika',
                          border:
                              OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller:
                            descriptionController,
                        maxLines: 3,
                        decoration:
                            const InputDecoration(
                          labelText: 'Açıklama',
                          border:
                              OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        value: isActive,
                        onChanged: (value) {
                          setDialogState(() {
                            isActive = value;
                          });
                        },
                        title: const Text(
                          'Vardiya Aktif',
                        ),
                        contentPadding:
                            EdgeInsets.zero,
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
                          Navigator.pop(
                            dialogContext,
                          );
                        },
                  child: const Text('İptal'),
                ),
                ElevatedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (startDate == null ||
                              endDate == null ||
                              startTime == null ||
                              endTime == null) {
                            showMessage(
                              'Tarih ve saat alanlarını doldurmalısınız.',
                              isError: true,
                            );
                            return;
                          }

                          final breakMinutes =
                              int.tryParse(
                            breakController.text
                                .trim(),
                          );

                          if (breakMinutes == null ||
                              breakMinutes < 0) {
                            showMessage(
                              'Mola süresi geçersiz.',
                              isError: true,
                            );
                            return;
                          }

                          setDialogState(() {
                            isSaving = true;
                          });

                          final success =
                              await updateSchedule(
                            scheduleId: schedule.id,
                            startDate: startDate!,
                            endDate: endDate!,
                            startTime: startTime!,
                            endTime: endTime!,
                            breakMinutes:
                                breakMinutes,
                            description:
                                descriptionController
                                    .text
                                    .trim(),
                            isActive: isActive,
                          );

                          if (!dialogContext.mounted) {
                            return;
                          }

                          if (success) {
                            Navigator.pop(
                              dialogContext,
                            );

                            await fetchSchedules();
                          } else {
                            setDialogState(() {
                              isSaving = false;
                            });
                          }
                        },
                  icon: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child:
                              CircularProgressIndicator(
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
          },
        );
      },
    );

    breakController.dispose();
    descriptionController.dispose();
  }

  Future<bool> updateSchedule({
    required int scheduleId,
    required DateTime startDate,
    required DateTime endDate,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required int breakMinutes,
    required String description,
    required bool isActive,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse(
              '${ApiConfig.baseUrl}/schedule/$scheduleId',
            ),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'user_id': widget.userId,
              'start_date':
                  formatDateForApi(startDate),
              'end_date':
                  formatDateForApi(endDate),
              'start_time':
                  formatTimeForApi(startTime),
              'end_time':
                  formatTimeForApi(endTime),
              'break_minutes': breakMinutes,
              'description': description,
              'is_active': isActive,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final dynamic decoded =
          jsonDecode(response.body);

      if (!mounted) return false;

      if (decoded is Map<String, dynamic> &&
          response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded['status'] == 'success') {
        showMessage(
          decoded['message']?.toString() ??
              'Vardiya güncellendi.',
        );

        return true;
      }

      showMessage(
        decoded is Map<String, dynamic>
            ? decoded['message']?.toString() ??
                'Vardiya güncellenemedi.'
            : 'Sunucudan geçersiz cevap alındı.',
        isError: true,
      );

      return false;
    } catch (e) {
      if (mounted) {
        showMessage(
          'Sunucuya bağlanılamadı: $e',
          isError: true,
        );
      }

      return false;
    }
  }

  Future<void> confirmDeactivate(
    AssignedSchedule schedule,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Vardiyayı Pasif Yap',
          ),
          content: Text(
            '${schedule.employeeName} adlı personelin '
            'vardiyası pasif duruma getirilsin mi?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text('Vazgeç'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              child: const Text('Pasif Yap'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await deactivateSchedule(schedule.id);
  }

  Future<void> deactivateSchedule(
    int scheduleId,
  ) async {
    try {
      final response = await http
          .patch(
            Uri.parse(
              '${ApiConfig.baseUrl}/schedule/'
              '$scheduleId/deactivate',
            ),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'user_id': widget.userId,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final dynamic decoded =
          jsonDecode(response.body);

      if (!mounted) return;

      if (decoded is Map<String, dynamic> &&
          response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded['status'] == 'success') {
        showMessage(
          decoded['message']?.toString() ??
              'Vardiya pasif yapıldı.',
        );

        await fetchSchedules();
      } else {
        showMessage(
          decoded is Map<String, dynamic>
              ? decoded['message']?.toString() ??
                  'Vardiya pasif yapılamadı.'
              : 'Sunucudan geçersiz cevap alındı.',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;

      showMessage(
        'Sunucuya bağlanılamadı: $e',
        isError: true,
      );
    }
  }

  void showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context)
        .hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? Colors.red.shade700
            : Colors.green.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayedSchedules =
        filteredSchedules;

    return Scaffold(
      backgroundColor:
          const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text(
          'Atanan Vardiyalar',
        ),
        actions: [
          IconButton(
            onPressed:
                isLoading ? null : fetchSchedules,
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Card(
              elevation: 2,
              child: Padding(
                padding:
                    const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller:
                            searchController,
                        onChanged: (_) {
                          setState(() {});
                        },
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Personel, şube veya açıklama ara',
                          prefixIcon:
                              Icon(Icons.search),
                          border:
                              OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child:
                          DropdownButtonFormField<
                              String>(
                        value: selectedStatus,
                        decoration:
                            const InputDecoration(
                          labelText: 'Durum',
                          prefixIcon:
                              Icon(Icons.filter_alt),
                          border:
                              OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Tümü',
                            child: Text('Tümü'),
                          ),
                          DropdownMenuItem(
                            value: 'Aktif',
                            child: Text('Aktif'),
                          ),
                          DropdownMenuItem(
                            value: 'Pasif',
                            child: Text('Pasif'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;

                          setState(() {
                            selectedStatus = value;
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Card(
                elevation: 2,
                child: isLoading
                    ? const Center(
                        child:
                            CircularProgressIndicator(),
                      )
                    : errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisSize:
                              MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 56,
                              color:
                                  Colors.red.shade700,
                            ),
                            const SizedBox(
                              height: 12,
                            ),
                            Text(
                              errorMessage!,
                              textAlign:
                                  TextAlign.center,
                            ),
                            const SizedBox(
                              height: 16,
                            ),
                            ElevatedButton.icon(
                              onPressed:
                                  fetchSchedules,
                              icon: const Icon(
                                Icons.refresh,
                              ),
                              label: const Text(
                                'Tekrar Dene',
                              ),
                            ),
                          ],
                        ),
                      )
                    : displayedSchedules.isEmpty
                    ? const Center(
                        child: Text(
                          'Gösterilecek vardiya bulunamadı.',
                        ),
                      )
                    : Scrollbar(
                        thumbVisibility: true,
                        child:
                            SingleChildScrollView(
                          scrollDirection:
                              Axis.horizontal,
                          child:
                              SingleChildScrollView(
                            child: DataTable(
                              headingRowHeight: 56,
                              dataRowMinHeight: 60,
                              dataRowMaxHeight: 80,
                              columns: const [
                                DataColumn(
                                  label:
                                      Text('Personel'),
                                ),
                                DataColumn(
                                  label: Text('Şube'),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Başlangıç Tarihi',
                                  ),
                                ),
                                DataColumn(
                                  label: Text(
                                    'Bitiş Tarihi',
                                  ),
                                ),
                                DataColumn(
                                  label: Text('Saat'),
                                ),
                                DataColumn(
                                  label: Text('Mola'),
                                ),
                                DataColumn(
                                  label:
                                      Text('Açıklama'),
                                ),
                                DataColumn(
                                  label: Text('Durum'),
                                ),
                                DataColumn(
                                  label:
                                      Text('İşlemler'),
                                ),
                              ],
                              rows:
                                  displayedSchedules
                                      .map(
                                (schedule) {
                                  return DataRow(
                                    cells: [
                                      DataCell(
                                        Text(
                                          schedule
                                              .employeeName,
                                          style:
                                              const TextStyle(
                                            fontWeight:
                                                FontWeight
                                                    .w600,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          schedule
                                              .branchName,
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          formatDate(
                                            schedule
                                                .startDate,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          formatDate(
                                            schedule
                                                .endDate,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '${schedule.startTime} - '
                                          '${schedule.endTime}',
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          '${schedule.breakMinutes} dk',
                                        ),
                                      ),
                                      DataCell(
                                        SizedBox(
                                          width: 180,
                                          child: Text(
                                            schedule
                                                    .description
                                                    .isEmpty
                                                ? '-'
                                                : schedule
                                                    .description,
                                            overflow:
                                                TextOverflow
                                                    .ellipsis,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Chip(
                                          label: Text(
                                            schedule
                                                    .isActive
                                                ? 'Aktif'
                                                : 'Pasif',
                                          ),
                                          avatar: Icon(
                                            schedule
                                                    .isActive
                                                ? Icons
                                                    .check_circle
                                                : Icons
                                                    .cancel,
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Row(
                                          mainAxisSize:
                                              MainAxisSize
                                                  .min,
                                          children: [
                                            IconButton(
                                              tooltip:
                                                  'Düzenle',
                                              onPressed: () {
                                                showEditDialog(
                                                  schedule,
                                                );
                                              },
                                              icon:
                                                  const Icon(
                                                Icons.edit,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip:
                                                  'Pasif Yap',
                                              onPressed:
                                                  schedule
                                                          .isActive
                                                      ? () {
                                                          confirmDeactivate(
                                                            schedule,
                                                          );
                                                        }
                                                      : null,
                                              icon:
                                                  const Icon(
                                                Icons
                                                    .block,
                                              ),
                                            ),
                                          ],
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
            ),
          ],
        ),
      ),
    );
  }
}

class AssignedSchedule {
  final int id;
  final int employeeId;
  final String employeeName;
  final int? branchId;
  final String branchName;
  final String? startDate;
  final String? endDate;
  final String startTime;
  final String endTime;
  final int breakMinutes;
  final String description;
  final bool isActive;

  const AssignedSchedule({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.branchId,
    required this.branchName,
    required this.startDate,
    required this.endDate,
    required this.startTime,
    required this.endTime,
    required this.breakMinutes,
    required this.description,
    required this.isActive,
  });

  factory AssignedSchedule.fromJson(
    Map<String, dynamic> json,
  ) {
    return AssignedSchedule(
      id: int.tryParse(
            (json['id'] ?? 0).toString(),
          ) ??
          0,
      employeeId: int.tryParse(
            (json['employee_id'] ?? 0)
                .toString(),
          ) ??
          0,
      employeeName:
          (json['employee_name'] ?? '-')
              .toString(),
      branchId: json['branch_id'] == null
          ? null
          : int.tryParse(
              json['branch_id'].toString(),
            ),
      branchName:
          (json['branch_name'] ?? '-')
              .toString(),
      startDate:
          json['start_date']?.toString(),
      endDate: json['end_date']?.toString(),
      startTime:
          (json['start_time'] ?? '-')
              .toString(),
      endTime:
          (json['end_time'] ?? '-')
              .toString(),
      breakMinutes: int.tryParse(
            (json['break_minutes'] ?? 0)
                .toString(),
          ) ??
          0,
      description:
          (json['description'] ?? '')
              .toString(),
      isActive:
          json['is_active'] == true ||
          json['is_active'] == 1 ||
          json['is_active']
                  ?.toString()
                  .toLowerCase() ==
              'true',
    );
  }
}