import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telephony/telephony.dart';
import 'package:uuid/uuid.dart';

import '../supabase_client.dart';
import '../utils/app_logger.dart';
import '../utils/sms_formatter.dart';
import 'sim_service.dart';
import 'ussd_engine.dart';

@pragma('vm:entry-point')
Future<void> handleBackgroundSms(SmsMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await GatewaySupabase.initialize();
  await SmsReceiverService().handleMessage(
    message.address ?? '',
    message.body ?? '',
  );
}

class SmsReceiverService {
  static bool _isListening = false;

  final Telephony _telephony = Telephony.instance;
  late final UssdEngine _engine = UssdEngine(sendSms: _sendManagedSms);
  final _uuid = const Uuid();

  Future<void> start() async {
    if (kIsWeb) return;
    if (_isListening) return;
    _telephony.listenIncomingSms(
      onNewMessage: (SmsMessage message) {
        unawaited(handleMessage(message.address ?? '', message.body ?? ''));
      },
      onBackgroundMessage: handleBackgroundSms,
      listenInBackground: true,
    );
    _isListening = true;
    AppLogger.instance.success('BUY FROM LANGO SMS receiver listening');
  }

  String normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.startsWith('+')) return digits;
    if (digits.startsWith('00')) return '+${digits.substring(2)}';
    if (digits.startsWith('0')) return '+256${digits.substring(1)}';
    return '+256$digits';
  }

  Future<int?> _receivingSubscriptionId() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getInt('sim_subscription_id');
    if (saved != null) return saved;
    final slots = await SimService().getSimSlots();
    return slots.isEmpty ? null : slots.first.subscriptionId;
  }

  Future<String> _gatewayPhone() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString('gateway_phone')?.trim() ?? '';
  }

  bool _isEntryKeyword(String body) {
    final trimmed = body.trim();
    final upper = trimmed.toUpperCase();
    return upper == 'BFL' ||
        upper == 'BUYFROMLANGO' ||
        upper.startsWith('BFL ') ||
        upper.startsWith('BUYFROMLANGO ');
  }

  Future<void> handleMessage(String sender, String body) async {
    final normalizedSender = normalizePhone(sender);
    final sessionId = _uuid.v4();
    int? subscriptionId;
    String gatewayPhone = '';

    try {
      subscriptionId = await _receivingSubscriptionId();
    } catch (error) {
      AppLogger.instance.error('Could not read SMS subscription: $error');
    }
    try {
      gatewayPhone = await _gatewayPhone();
    } catch (error) {
      AppLogger.instance.error('Could not read gateway phone: $error');
    }

    final loggedBody = UssdEngine.redactShortcutPin(body);
    try {
      await GatewaySupabase.client.from('incoming_sms').insert({
        'sender': normalizedSender,
        'body': loggedBody,
        'subscription_id': subscriptionId,
        'session_id': sessionId,
        'gateway_phone': gatewayPhone,
      });
    } catch (error) {
      AppLogger.instance.error('Could not log inbound SMS: $error');
    }

    AppLogger.instance.info(
      'Inbound SMS from $normalizedSender: '
      '${loggedBody.length > 60 ? '${loggedBody.substring(0, 60)}...' : loggedBody}',
    );

    final isEntry = _isEntryKeyword(body);
    String? reply;

    try {
      reply = await _engine.handleSellerReply(normalizedSender, body);
    } catch (error) {
      AppLogger.instance.error('Could not handle seller reply: $error');
    }

    if (reply == null) {
      bool hasSession = false;
      try {
        hasSession = await _engine.hasActiveSession(normalizedSender);
      } catch (error) {
        AppLogger.instance.error(
          'Could not check BUY FROM LANGO session: $error',
        );
        reply = UssdEngine.getFriendlyError('ERR_GENERIC');
      }

      if (reply == null) {
        if (!hasSession && !isEntry) {
          reply = '👋 Welcome! Reply BFL to start buying or selling.';
        } else {
          try {
            reply = await _engine.process(normalizedSender, body);
          } catch (error) {
            AppLogger.instance.error(
              'Could not process marketplace SMS: $error',
            );
            reply = UssdEngine.getFriendlyError('ERR_GENERIC');
          }
        }
      }
    }

    if (reply == null) return;

    await _sendAndLogReply(
      to: normalizedSender,
      message: reply,
      sessionId: sessionId,
      subscriptionId: subscriptionId,
      gatewayPhone: gatewayPhone,
    );
  }

  Future<void> _sendManagedSms(String to, String message) async {
    int? subscriptionId;
    String gatewayPhone = '';
    try {
      subscriptionId = await _receivingSubscriptionId();
    } catch (_) {}
    try {
      gatewayPhone = await _gatewayPhone();
    } catch (_) {}
    await _sendAndLogReply(
      to: normalizePhone(to),
      message: message,
      sessionId: _uuid.v4(),
      subscriptionId: subscriptionId,
      gatewayPhone: gatewayPhone,
    );
  }

  Future<void> _sendAndLogReply({
    required String to,
    required String message,
    required String sessionId,
    required int? subscriptionId,
    required String gatewayPhone,
  }) async {
    final finalMessage = SmsFormatter.enforceLimit(message);
    if (finalMessage != message) {
      AppLogger.instance.error(
        'Reply truncated before sending to stay within SMS limit.',
      );
    }

    var status = 'sent';
    String? sendError;
    try {
      await _telephony.sendSms(
        to: to,
        message: finalMessage,
        isMultipart: false,
      );
      AppLogger.instance.success('Instant BUY FROM LANGO reply sent');
    } catch (error) {
      status = 'pending';
      sendError = error.toString();
      AppLogger.instance.error('Instant SMS send failed: $error');
    }

    try {
      await GatewaySupabase.client.from('outbound_sms').insert({
        'phone': to,
        'message': finalMessage,
        'status': status,
        'attempts': 0,
        'last_error': sendError,
        'session_id': sessionId,
        'reply_to_subscription_id': subscriptionId,
        'gateway_phone': gatewayPhone,
      });
    } catch (error) {
      AppLogger.instance.error('Could not log outbound SMS: $error');
    }
  }
}
