import 'dart:developer';

import 'package:flutter/widgets.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_contacts/models/contact/contact.dart';
import 'package:material_ui/material_ui.dart';

class ContactPage extends StatefulWidget {
  const ContactPage({super.key});

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> {
  List<Contact> _contacts = [];
  bool _isLoading = true;
  bool _permissionsGranted = false;

  @override
  void initState() {
    super.initState();
    _initPermissions();
  }

  Future<void> _initPermissions() async {
    final status = await FlutterContacts.permissions.request(PermissionType.readWrite);
    setState(() {
      _permissionsGranted = status == PermissionStatus.granted;
    });
    if (_permissionsGranted) {
      _loadContacts();
    }
  }

  Future<void> _loadContacts() async {
    List<Contact> contacts = [];
    if (_permissionsGranted) {
      try {
        contacts = await FlutterContacts.getAll(properties: {ContactProperty.name, ContactProperty.phone});
      } catch (e) {
        log('Error fetching contacts: $e');
      }
    }
    setState(() {
      _contacts = contacts;
      _isLoading = false;
    });
  }

  String? _extractPhoneNumber(Contact contact) {
    final phones = contact.phones;
    if (phones.isNotEmpty) {
      final number = phones.first.number;
      final digitsOnly = number.replaceAll(RegExp(r'\D'), '');
      return digitsOnly.isNotEmpty ? digitsOnly : null;
    }
    return null;
  }

  String? _lookupZegoUserId(String phoneNumber) {
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Contacts'), backgroundColor: Colors.black, elevation: 0),
      body: _permissionsGranted
          ? _buildContactsList()
          : const Text('Permission denied', style: TextStyle(color: Colors.white)),
    );
  }

  Widget _buildContactsList() {
    if (_contacts.isEmpty) {
      return const Center(
        child: Text('No contacts found', style: TextStyle(color: Colors.white)),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _contacts.length,
      itemBuilder: (context, index) {
        final contact = _contacts[index];
        final phoneNumber = _extractPhoneNumber(contact);

        return Card(
          color: Colors.grey[900],
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: CircleAvatar(
              radius: 26,
              backgroundColor: Colors.black,
              child: Text(
                contact.displayName?[0] ?? '?',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
            title: Text(contact.displayName ?? '-', style: const TextStyle(color: Colors.white, fontSize: 16)),
            subtitle: phoneNumber != null
                ? Text(
                    '+${phoneNumber.substring(0, 3)}****${phoneNumber.substring(phoneNumber.length - 4)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  )
                : const Text('-', style: TextStyle(color: Colors.grey, fontSize: 12)),
            trailing: phoneNumber != null
                ? ElevatedButton(
                    onPressed: () {
                      final zegoId = _lookupZegoUserId(phoneNumber);
                      if (zegoId != null) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Calling $zegoId')));
                      } else {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('User not registered')));
                      }
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                    child: const Text('Call'),
                  )
                : null,
          ),
        );
      },
    );
  }
}
