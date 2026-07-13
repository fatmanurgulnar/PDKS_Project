import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class AddEmployeePage extends StatefulWidget {
  const AddEmployeePage({super.key});

  @override
  State<AddEmployeePage> createState() => _AddEmployeePageState();
}

class _AddEmployeePageState extends State<AddEmployeePage> {
  final String baseUrl = "http://192.168.1.184:8000";

  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  final TextEditingController personCodeController =
      TextEditingController();

  final TextEditingController tcknController = TextEditingController();
  final TextEditingController nameController = TextEditingController();
  final TextEditingController surnameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  final TextEditingController departmentIdController =
      TextEditingController();

  final TextEditingController branchIdController =
      TextEditingController();

  String selectedRole = "Employee";

  bool isSaving = false;
  bool obscurePassword = true;

  Future<void> saveEmployee() async {
    if (!(formKey.currentState?.validate() ?? false)) {
      return;
    }

    final int? departmentId =
        int.tryParse(departmentIdController.text.trim());

    final int? branchId =
        int.tryParse(branchIdController.text.trim());

    if (departmentId == null) {
      showMessage(
        "Departman ID geçerli bir sayı olmalıdır",
        isError: true,
      );
      return;
    }

    if (branchId == null) {
      showMessage(
        "Şube ID geçerli bir sayı olmalıdır",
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
            Uri.parse("$baseUrl/admin/add-user"),
            headers: {
              "Content-Type": "application/json",
            },
            body: jsonEncode({
              "person_code": personCodeController.text.trim(),
              "tckn": tcknController.text.trim(),
              "ad": nameController.text.trim(),
              "soyad": surnameController.text.trim(),
              "password": passwordController.text,
              "department_id": departmentId,
              "branch_id": branchId,
              "role": selectedRole,
            }),
          )
          .timeout(
            const Duration(seconds: 10),
          );

      final Map<String, dynamic> data =
          jsonDecode(response.body);

      if (!mounted) return;

      if (data["status"] == "success") {
        showMessage(
          data["message"] ?? "Çalışan başarıyla eklendi",
        );

        clearForm();
      } else {
        showMessage(
          data["message"] ?? "Çalışan eklenemedi",
          isError: true,
        );
      }
    } on FormatException {
      if (!mounted) return;

      showMessage(
        "Sunucudan geçersiz cevap geldi",
        isError: true,
      );
    } catch (e) {
      if (!mounted) return;

      showMessage(
        "Sunucuya bağlanılamadı",
        isError: true,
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
    formKey.currentState?.reset();

    personCodeController.clear();
    tcknController.clear();
    nameController.clear();
    surnameController.clear();
    passwordController.clear();
    departmentIdController.clear();
    branchIdController.clear();

    setState(() {
      selectedRole = "Employee";
    });
  }

  void showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  void dispose() {
    personCodeController.dispose();
    tcknController.dispose();
    nameController.dispose();
    surnameController.dispose();
    passwordController.dispose();
    departmentIdController.dispose();
    branchIdController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Çalışan Ekle"),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.person_add_alt_1,
                  size: 72,
                  color: Colors.blue,
                ),

                const SizedBox(height: 12),

                const Text(
                  "Yeni Çalışan Kaydı",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 28),

                TextFormField(
                  controller: personCodeController,
                  decoration: const InputDecoration(
                    labelText: "Personel Kodu",
                    hintText: "Örnek: P001",
                    prefixIcon: Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty) {
                      return "Personel kodu boş bırakılamaz";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: tcknController,
                  keyboardType: TextInputType.number,
                  maxLength: 11,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: const InputDecoration(
                    labelText: "TC Kimlik Numarası",
                    prefixIcon:
                        Icon(Icons.credit_card_outlined),
                    border: OutlineInputBorder(),
                    counterText: "",
                  ),
                  validator: (value) {
                    final String text =
                        value?.trim() ?? "";

                    if (text.isEmpty) {
                      return "TC kimlik numarası boş bırakılamaz";
                    }

                    if (text.length != 11) {
                      return "TC kimlik numarası 11 haneli olmalıdır";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: nameController,
                  textCapitalization:
                      TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: "Ad",
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty) {
                      return "Ad boş bırakılamaz";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: surnameController,
                  textCapitalization:
                      TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: "Soyad",
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty) {
                      return "Soyad boş bırakılamaz";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  decoration: InputDecoration(
                    labelText: "Şifre",
                    prefixIcon:
                        const Icon(Icons.lock_outline),
                    border: const OutlineInputBorder(),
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
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return "Şifre boş bırakılamaz";
                    }

                    if (value.length < 4) {
                      return "Şifre en az 4 karakter olmalıdır";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: departmentIdController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: const InputDecoration(
                    labelText: "Departman ID",
                    hintText: "Örnek: 1",
                    prefixIcon: Icon(Icons.groups_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty) {
                      return "Departman ID boş bırakılamaz";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: branchIdController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: const InputDecoration(
                    labelText: "Şube ID",
                    hintText: "Örnek: 1",
                    prefixIcon:
                        Icon(Icons.business_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null ||
                        value.trim().isEmpty) {
                      return "Şube ID boş bırakılamaz";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: selectedRole,
                  decoration: const InputDecoration(
                    labelText: "Rol",
                    prefixIcon: Icon(
                      Icons.admin_panel_settings_outlined,
                    ),
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: "Employee",
                      child: Text("Çalışan"),
                    ),
                    DropdownMenuItem(
                      value: "Admin",
                      child: Text("Admin / İK"),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;

                    setState(() {
                      selectedRole = value;
                    });
                  },
                ),

                const SizedBox(height: 28),

                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed:
                        isSaving ? null : saveEmployee,
                    icon: isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      isSaving
                          ? "Kaydediliyor..."
                          : "Çalışanı Kaydet",
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}