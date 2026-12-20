import 'dart:developer';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';
import 'package:zego_uikit_signaling_plugin/zego_uikit_signaling_plugin.dart';
import 'package:voip/main.dart';
import 'package:voip/auth_service.dart';

const _zegoAppID = 393000948;
const _zegoAppSign = 'c87af2b47ae03654255b101fc206ee35b9adb52667a00543c9ad2d22289083ec';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AuthService _auth;
  String? _currentUserId;
  bool _isInitialized = false;
  bool _isLoggedIn = false;
  List<Map<String, String>> _contacts = [];
  bool _isLoadingContacts = false;
  bool _permissionsGranted = false;

  @override
  void initState() {
    super.initState();
    _auth = AuthService();
    _checkLoginAndLoadContacts();
  }

  Future<void> _checkLoginAndLoadContacts() async {
    final loggedIn = _auth.isLoggedIn();
    if (!mounted) return;
    setState(() {
      _currentUserId = _auth.getCurrentUserID();
      _isLoggedIn = loggedIn;
    });

    if (loggedIn && _currentUserId != null) {
      await _initZego();
      await _requestPermissionsAndLoadContacts();
    }
  }

  Future<void> _requestPermissionsAndLoadContacts() async {
    final status = await FlutterContacts.permissions.request(PermissionType.readWrite);
    print('contacts permission status: $status');
    setState(() {
      _permissionsGranted = status == PermissionStatus.granted;
    });

    if (_permissionsGranted) {
      await _loadContactsFromPhone();
    } else {
      print('contacts permission not granted');
    }
  }

  Future<void> _loadContactsFromPhone() async {
    if (!mounted) return;
    setState(() => _isLoadingContacts = true);

    final contacts = await FlutterContacts.getAll(properties: {ContactProperty.name, ContactProperty.phone});
    print('contacts fetched from phone: ${contacts.length}');

    final list = <Map<String, String>>[];
    for (final contact in contacts) {
      final phoneNumber = _extractPhoneNumber(contact);
      if (phoneNumber == null || phoneNumber.isEmpty) continue;

      final zegoUserId = await _auth.lookupUserByPhone(phoneNumber);

      list.add({
        'name': contact.displayName ?? 'Unknown',
        'phone': phoneNumber,
        if (zegoUserId != null) 'zegoUserId': zegoUserId,
      });
    }

    print('contacts with phone: ${list.length}');
    setState(() {
      _contacts = list;
      _isLoadingContacts = false;
    });
  }

  String toZegoUserId(String id) {
    return id.replaceAll('-', '');
  }

  String? _extractPhoneNumber(Contact contact) {
    final phones = contact.phones;
    if (phones.isNotEmpty) {
      final number = phones.first.number;
      if (number != null) {
        final digitsOnly = number.replaceAll(RegExp(r'\D'), '');
        return digitsOnly.length > 5 ? digitsOnly : null;
      }
    }
    return null;
  }

  Future<void> _initZego() async {
    final userId = _auth.getCurrentUserID();
    if (userId != null) {
      final invitationEvents = ZegoUIKitPrebuiltCallInvitationEvents()
        ..onIncomingCallReceived =
            (
              String callID,
              ZegoCallUser caller,
              ZegoCallInvitationType callType,
              List<ZegoCallUser> callees,
              String customData,
            ) {
              log('incoming call from ${caller.name} (${caller.id}), callID: $callID');
              _showIncomingCallDialog(callID, caller.name);
            }
        ..onIncomingCallCanceled = (String callID, ZegoCallUser caller, String customData) {
          log('incoming call canceled: $callID');
          Navigator.of(navigatorKey.currentContext!).popUntil((route) => route.isFirst);
        }
        ..onOutgoingCallAccepted = (String callID, ZegoCallUser callee) {
          log('call accepted by ${callee.name}, callID: $callID');
          _openCallPage(callID);
        }
        ..onIncomingCallTimeout = (String callID, ZegoCallUser caller) {
          log('incoming call timeout: $callID');
          Navigator.of(navigatorKey.currentContext!).popUntil((route) => route.isFirst);
        };

      await ZegoUIKitPrebuiltCallInvitationService().init(
        appID: _zegoAppID,
        appSign: _zegoAppSign,
        userID: toZegoUserId(userId),
        userName: toZegoUserId(userId),
        plugins: [ZegoUIKitSignalingPlugin()],
        config: ZegoCallInvitationConfig(missedCall: ZegoCallInvitationMissedCallConfig(enabled: true)),
        invitationEvents: invitationEvents,
      );
    }
    if (!mounted) return;
    setState(() => _isInitialized = true);
  }

  void _openCallPage(String callID) {
    if (!mounted) return;
    Navigator.push(
      navigatorKey.currentContext!,
      MaterialPageRoute(
        builder: (context) => ZegoUIKitPrebuiltCall(
          appID: _zegoAppID,
          appSign: _zegoAppSign,
          userID: toZegoUserId(_currentUserId ?? ''),
          userName: toZegoUserId(_currentUserId ?? ''),
          callID: callID,
          config: ZegoUIKitPrebuiltCallConfig.oneOnOneVoiceCall(),
          events: ZegoUIKitPrebuiltCallEvents(
            onCallEnd: (event, defaultAction) {
              Navigator.pop(context);
            },
          ),
        ),
      ),
    );
  }

  void _showIncomingCallDialog(String callID, String callerName) {
    showDialog(
      context: navigatorKey.currentContext!,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: Text('Incoming Call', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('From: $callerName', style: TextStyle(color: Colors.white, fontSize: 18)),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(context);
                    await ZegoUIKitPrebuiltCallInvitationService().accept();
                    _openCallPage(callID);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                  icon: const Icon(Icons.call),
                  label: const Text('Accept'),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(context);
                    await ZegoUIKitPrebuiltCallInvitationService().reject();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                  icon: const Icon(Icons.call_end),
                  label: const Text('Reject'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _callUser(Map<String, String> contact) async {
    final phoneNumber = contact['phone']!;
    final zegoUserId = contact['zegoUserId'] ?? '';
    if (zegoUserId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User tidak terdaftar di Zego')));
      return;
    }

    final callID = '${phoneNumber}_${DateTime.now().millisecondsSinceEpoch}';

    try {
      await ZegoUIKitPrebuiltCallInvitationService().send(
        invitees: [ZegoCallUser(toZegoUserId(zegoUserId), contact['name']!)],
        isVideoCall: false,
        callID: callID,
        timeoutSeconds: 60,
      );
      log('invitation sent to $zegoUserId, callID: $callID');
    } catch (e) {
      log('send invitation error: $e');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengirim undangan: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    if (!_isLoggedIn) {
      return const Scaffold(
        body: Center(
          child: Text('Please login first', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: () async {
              await _auth.logout();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Logged out')));
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const LoginPage()),
                (route) => false,
              );
            },
            child: const Text('Logout', style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_currentUserId == null) {
      return const Center(
        child: Text('Loading contacts...', style: TextStyle(color: Colors.white)),
      );
    }

    if (_isLoadingContacts) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }

    if (_contacts.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _contacts.length,
      itemBuilder: (context, index) {
        final contact = _contacts[index];
        final phoneNumber = contact['phone'] ?? '';
        return Card(
          color: Colors.grey[900],
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            title: Text(contact['name']!, style: const TextStyle(color: Colors.white, fontSize: 16)),
            subtitle: phoneNumber.isNotEmpty
                ? Text('+$phoneNumber', style: const TextStyle(color: Colors.grey, fontSize: 12))
                : null,
            trailing: contact['zegoUserId'] != null
                ? ElevatedButton(
                    onPressed: () => _callUser(contact),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                    child: const Text('Call'),
                  )
                : const Text('Not registered', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Text(
        'No contacts found on phone.',
        style: TextStyle(color: Colors.white, fontSize: 16),
        textAlign: TextAlign.center,
      ),
    );
  }
}
