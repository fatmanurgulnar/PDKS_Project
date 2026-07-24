import 'package:flutter/material.dart';
import 'manager_movements_page.dart';
import 'schedule_page.dart';
import 'default_schedule_page.dart';
import 'assigned_schedules_page.dart';

class BranchManagerPage extends StatelessWidget {
  final int userId;
  final String name;

  const BranchManagerPage({
    super.key,
    required this.userId,
    required this.name,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text('Şube Müdürü Paneli'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Çıkış Yap',
            icon: const Icon(Icons.logout),
            onPressed: () {
              Navigator.pushNamedAndRemoveUntil(
                context,
                '/',
                (route) => false,
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 850,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  color: Colors.white,
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Row(
                      children: [
                        Container(
                          width: 75,
                          height: 75,
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(
                            Icons.manage_accounts,
                            size: 42,
                            color: Colors.blue,
                          ),
                        ),
                        const SizedBox(width: 22),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hoş geldiniz, $name',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Şubenizde çalışan personellerin çalışma planlarını ve güncel giriş-çıkış hareketlerini buradan yönetebilirsiniz.',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                const Text(
                  'Çalışma Planı Yönetimi',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Yapmak istediğiniz işlemi seçin.',
                  style: TextStyle(
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 18),
              LayoutBuilder(
  builder: (context, constraints) {
    final bool isWide =
        constraints.maxWidth >= 700;

    final Widget scheduleCard =
        _buildManagementCard(
      icon: Icons.calendar_month_outlined,
      title: 'Vardiya Atama',
      description:
          'Belirli bir tarih aralığı için çalışanlara geçici vardiya atayın.',
      buttonText: 'Vardiya Yönetimine Git',
      fixedHeight: isWide ? 330 : 340,
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SchedulePage(
              userId: userId,
              role: 'BranchManager',
            ),
          ),
        );
      },
    );

    final Widget assignedSchedulesCard =
    _buildManagementCard(
  icon: Icons.view_list_outlined,
  title: 'Atanan Vardiyalar',
  description:
      'Şubenizdeki çalışanlara atanmış vardiyaları görüntüleyin, düzenleyin veya pasif yapın.',
  buttonText: 'Atanan Vardiyaları Gör',
  fixedHeight: isWide ? 330 : 340,
  onPressed: () {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssignedSchedulesPage(
          userId: userId,
          role: 'BranchManager',
        ),
      ),
    );
  },
);

    final Widget defaultScheduleCard =
        _buildManagementCard(
      icon: Icons.schedule_outlined,
      title: 'Normal Çalışma Planı',
      description:
          'Çalışanların kalıcı giriş, çıkış ve mola sürelerini yönetin.',
      buttonText:
          'Normal Çalışma Planına Git',
      fixedHeight: isWide ? 330 : 340,
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                DefaultSchedulePage(
              userId: userId,
              isBranchManager: true,
            ),
          ),
        );
      },
    );

    final Widget movementsCard =
        _buildManagementCard(
      icon: Icons.monitor_heart_outlined,
      title: 'Şube Hareketleri',
      description:
          'Şubenizdeki çalışanların bugünkü giriş ve çıkış hareketlerini görüntüleyin.',
      buttonText: 'Hareketleri Görüntüle',
      fixedHeight: isWide ? 330 : 340,
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ManagerMovementsPage(
              managerId: userId,
            ),
          ),
        );
      },
    );

    if (isWide) {
  return Column(
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: scheduleCard,
          ),
          const SizedBox(width: 20),
          Expanded(
            child: assignedSchedulesCard,
          ),
        ],
      ),
      const SizedBox(height: 20),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: defaultScheduleCard,
          ),
          const SizedBox(width: 20),
          Expanded(
            child: movementsCard,
          ),
        ],
      ),
    ],
  );
}

    return Column(
      children: [
        scheduleCard,
        const SizedBox(height: 18),
        assignedSchedulesCard,
        const SizedBox(height: 18),
        defaultScheduleCard,
        const SizedBox(height: 18),
        movementsCard,
      ],
    );
  },
),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildManagementCard({
    required IconData icon,
    required String title,
    required String description,
    required String buttonText,
    required VoidCallback onPressed,
    double? fixedHeight,
  }) {
    return SizedBox(
      height: fixedHeight,
      child: Card(
        color: Colors.white,
        elevation: 2,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 31,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Text(
                  description,
                  style: const TextStyle(
                    color: Colors.grey,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: onPressed,
                  icon: Icon(icon),
                  label: Text(
                    buttonText,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}