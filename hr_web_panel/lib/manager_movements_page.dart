import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class ManagerMovementsPage extends StatefulWidget {
  final int managerId;

  const ManagerMovementsPage({
    super.key,
    required this.managerId,
  });

  @override
  State<ManagerMovementsPage> createState() =>
      _ManagerMovementsPageState();
}

class _ManagerMovementsPageState
    extends State<ManagerMovementsPage> {
  bool isLoading = true;
  String? errorMessage;

  List<Map<String, dynamic>> movements = [];

  @override
  void initState() {
    super.initState();
    fetchMovements();
  }

  Future<void> fetchMovements() async {
    try {
      final response = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}'
              '/manager/branch-movements/${widget.managerId}',
            ),
          )
          .timeout(const Duration(seconds: 10));

      final dynamic decoded = jsonDecode(response.body);

      if (!mounted) return;

      if (decoded is! Map<String, dynamic>) {
        setState(() {
          errorMessage = 'Sunucudan geçersiz cevap alındı.';
          isLoading = false;
        });
        return;
      }

      if (response.statusCode != 200 ||
          decoded['status'] != 'success') {
        setState(() {
          errorMessage =
              decoded['message']?.toString() ??
                  'Hareketler alınamadı.';
          isLoading = false;
        });
        return;
      }

      final dynamic movementData = decoded['movements'];

      setState(() {
        movements = movementData is List
            ? movementData
                .whereType<Map<String, dynamic>>()
                .toList()
            : [];

        isLoading = false;
        errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = 'Sunucuya bağlanılamadı.';
        isLoading = false;
      });
    }
  }

  Future<void> refreshMovements() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    await fetchMovements();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text('Şube Hareketleri'),
        actions: [
          IconButton(
            onPressed: refreshMovements,
            icon: const Icon(Icons.refresh),
            tooltip: 'Yenile',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refreshMovements,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (errorMessage != null) {
      return ListView(
        children: [
          const SizedBox(height: 180),
          Center(
            child: Column(
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(errorMessage!),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: refreshMovements,
                  child: const Text('Tekrar Dene'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (movements.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 180),
          Center(
            child: Text(
              'Bugün şubede hareket bulunamadı.',
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: movements.length,
      separatorBuilder: (_, __) =>
          const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final movement = movements[index];

        final String movementType =
            movement['movementType']?.toString() ?? '';

        final bool isCheckIn =
            movementType.toLowerCase() == 'checkin';

        return Card(
          child: ListTile(
            leading: CircleAvatar(
              child: Icon(
                isCheckIn
                    ? Icons.login
                    : Icons.logout,
              ),
            ),
            title: Text(
              movement['name']?.toString() ??
                  'Bilinmeyen çalışan',
            ),
            subtitle: Text(
              movement['movementText']?.toString() ?? '',
            ),
            trailing: Text(
              movement['movementTime']?.toString() ??
                  '--:--',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }
}