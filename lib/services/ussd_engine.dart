import '../supabase_client.dart';
import '../utils/sms_formatter.dart';

typedef OutboundSmsSender = Future<void> Function(String to, String message);

class UssdEngine {
  UssdEngine({OutboundSmsSender? sendSms}) : _sendSms = sendSms;

  final OutboundSmsSender? _sendSms;

  static const String mainMenu =
      '🇺🇬 BUY FROM LANGO\n'
      '1. Buy Produce\n'
      '2. Sell Produce\n'
      '3. Co-ops\n'
      '4. Demands\n'
      '5. Account\n'
      'Reply with a number:';

  static final RegExp _powerCommandPattern = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+(?:ADD|SELL)\s+(.+)\s+([\d,]+(?:\.\d{1,2})?)\s+([A-Za-z]+)\s+([\d,]+(?:\.\d{1,2})?)\s+(.+?)\s+(\d{4})$',
    caseSensitive: false,
  );
  static final RegExp _powerCommandPrefix = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+(?:ADD|SELL)\s+',
    caseSensitive: false,
  );
  static final RegExp _registrationCommandPattern = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+REGISTER\s+(.+\S)\s+(\d{4})$',
    caseSensitive: false,
  );
  static final RegExp _registrationCommandPrefix = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+REGISTER(?:\s|$)',
    caseSensitive: false,
  );
  static final RegExp _accountDeletePinPattern = RegExp(
    r'^((?:BFL|BUYFROMLANGO)\s+ACCOUNT\s+DELETE\s+)(\d{4})(?=\s|$)',
    caseSensitive: false,
  );
  static final RegExp _itemMutationCommandPattern = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+ITEM\s+(?:ADD|UPDATE|DELETE)\s+',
    caseSensitive: false,
  );
  static final RegExp _pinResetCommandPattern = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+ACCOUNT\s+(?:PIN\s+)?RESET(?:\s+|\s*\|\s*|\s*,\s*)(\d{4})(?:\s*\|\s*|\s*,\s*|\s+)(\d{4})$',
    caseSensitive: false,
  );
  static final RegExp _shortcutCommandPattern = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+(BUY|CONTACT|OFFER|ADD|SELL|COOP|COOPS|DEMAND|ACCOUNT|ITEM|ITEMS|LISTINGS|REPORT|SELECT|BACK|HELP)(?:\s+([\s\S]*))?$',
    caseSensitive: false,
  );
  static final RegExp _prefixedReplyPattern = RegExp(
    r'^(?:BFL|BUYFROMLANGO)\s+([\s\S]+)$',
    caseSensitive: false,
  );

  static String getFriendlyError(String errorCode) {
    switch (errorCode) {
      case 'ERR_LOCATION':
        return '❌ We could not find that location in Lango.\nReply 1 to try again.';
      case 'ERR_NUMBER':
        return '❌ Please reply with a valid number.\n(e.g., 5000)';
      case 'ERR_PIN':
        return '❌ Incorrect PIN. Please try again or reply 0 to cancel.';
      case 'ERR_EMPTY':
        return '❌ We couldn\'t find any listings for that item right now.\nReply 0 to go back.';
      default:
        return '❌ Sorry, something went wrong. Please try again.';
    }
  }

  bool isStartMessage(String message) {
    final input = message.trim().toUpperCase();
    return input == 'BFL' || input == 'BUYFROMLANGO';
  }

  bool isPowerCommand(String message) =>
      _powerCommandPattern.hasMatch(message.trim());

  bool isRegistrationCommand(String message) =>
      _registrationCommandPattern.hasMatch(message.trim());

  bool isShortcutCommand(String message) =>
      _shortcutCommandPattern.hasMatch(message.trim());

  static String redactShortcutPin(String message) {
    final trimmedMessage = message.trim();
    if (RegExp(r'^\d{4}$').hasMatch(trimmedMessage)) {
      return '[REDACTED]';
    }
    if (RegExp(r'^\d{4}\s*[|,]\s*\d{4}$').hasMatch(trimmedMessage)) {
      return trimmedMessage.replaceAll(RegExp(r'\d{4}'), '[REDACTED]');
    }
    if (_registrationCommandPattern.hasMatch(trimmedMessage)) {
      return '${trimmedMessage.substring(0, trimmedMessage.length - 4)}[REDACTED]';
    }
    if (_powerCommandPattern.hasMatch(trimmedMessage)) {
      return '${trimmedMessage.substring(0, trimmedMessage.length - 4)}[REDACTED]';
    }
    final deleteMatch = _accountDeletePinPattern.firstMatch(trimmedMessage);
    if (deleteMatch != null) {
      return '${deleteMatch.group(1)}[REDACTED]'
          '${trimmedMessage.substring(deleteMatch.end)}';
    }
    if (_itemMutationCommandPattern.hasMatch(trimmedMessage)) {
      final separator = trimmedMessage.contains('|') ? '|' : ',';
      final pin = trimmedMessage.split(separator).last.trim();
      if (RegExp(r'^\d{4}$').hasMatch(pin)) {
        final lastSeparator = trimmedMessage.lastIndexOf(separator);
        if (lastSeparator >= 0) {
          return '${trimmedMessage.substring(0, lastSeparator + 1)} [REDACTED]';
        }
      }
    }
    if (_pinResetCommandPattern.hasMatch(trimmedMessage)) {
      final matches = RegExp(r'\d{4}').allMatches(trimmedMessage).toList();
      var redacted = trimmedMessage;
      for (var i = matches.length - 1; i >= 0; i--) {
        final match = matches[i];
        redacted =
            '${redacted.substring(0, match.start)}[REDACTED]${redacted.substring(match.end)}';
      }
      return redacted;
    }
    return message;
  }

  Future<bool> hasActiveSession(String phone) async {
    final session = await GatewaySupabase.client
        .from('sessions')
        .select('phone')
        .eq('phone', phone)
        .maybeSingle();
    return session != null;
  }

  Future<bool> isAccountBlocked(String phone) async {
    final user = await _user(phone, columns: 'is_blocked');
    return user?['is_blocked'] == true;
  }

  Future<String?> process(String phone, String message) async {
    if (await isAccountBlocked(phone)) {
      return '⛔ This account is blocked. Contact BUY FROM LANGO support.';
    }
    final input = message.trim();
    final powerCommand = _powerCommandPattern.firstMatch(input);
    if (powerCommand != null) {
      return _handlePowerCommand(phone, input, powerCommand);
    }
    if (_powerCommandPrefix.hasMatch(input)) {
      return '❌ Use: BFL ADD NAME QTY UNIT PRICE LOCATION PIN';
    }

    if (_registrationCommandPrefix.hasMatch(input)) {
      final registrationCommand = _registrationCommandPattern.firstMatch(input);
      if (registrationCommand == null) {
        return '❌ Use: BFL REGISTER FULL NAME 1234';
      }
      return _registerFromShortcut(phone, registrationCommand);
    }

    final shortcut = _shortcutCommandPattern.firstMatch(input);
    if (shortcut != null) {
      return _processShortcut(
        phone,
        shortcut.group(1)!.toUpperCase(),
        shortcut.group(2)?.trim() ?? '',
      );
    }

    if (isStartMessage(input)) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }

    final session = await GatewaySupabase.client
        .from('sessions')
        .select('current_menu,context_data')
        .eq('phone', phone)
        .maybeSingle();
    if (session == null) return null;

    final menu = session['current_menu'] as String? ?? 'MAIN_MENU';
    final context = _context(session['context_data']);
    final dispatchInput =
        _prefixedReplyPattern.firstMatch(input)?.group(1)?.trim() ?? input;

    if (dispatchInput == '0' && menu != 'MAIN_MENU') {
      if (menu == 'AWAITING_PIN' || menu == 'PIN_SETUP') {
        await _saveSession(phone, 'MAIN_MENU', {});
        return mainMenu;
      }
      if (menu == 'AWAITING_DELETE_PIN' ||
          menu == 'AWAITING_DELETE_PRODUCT_PIN' ||
          menu == 'AWAITING_RESET_PINS' ||
          menu == 'MY_LISTINGS' ||
          menu == 'CONFIRM_DELETE_PRODUCT') {
        await _saveSession(phone, 'MY_ACCOUNT', {});
        return _myAccountMenu();
      }
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }

    try {
      return await _dispatch(phone, menu, dispatchInput, context);
    } catch (e) {
      return getFriendlyError('ERR_GENERIC');
    }
  }

  Future<String> _processShortcut(
    String phone,
    String action,
    String arguments,
  ) async {
    switch (action) {
      case 'BUY':
        return _shortcutBuy(phone, arguments);
      case 'CONTACT':
        return _shortcutProductAction(phone, arguments, 'contact');
      case 'OFFER':
        return _shortcutProductAction(phone, arguments, 'offer');
      case 'SELL':
      case 'ADD':
        return _startSellFlow(phone);
      case 'COOP':
      case 'COOPS':
        return _shortcutCoop(phone, arguments);
      case 'DEMAND':
        return _shortcutDemand(phone, arguments);
      case 'ACCOUNT':
        return _shortcutAccount(phone, arguments);
      case 'ITEM':
        return _shortcutItem(phone, arguments);
      case 'ITEMS':
        return arguments.isEmpty
            ? _startMyListings(phone)
            : '❌ Use: BFL ITEMS.';
      case 'REPORT':
        return _reportShortcut(phone, arguments);
      case 'LISTINGS':
        if (arguments.isNotEmpty) {
          return '❌ Use: BFL LISTINGS, then BFL SELECT NUMBER.';
        }
        return _startMyListings(phone);
      case 'SELECT':
        return _shortcutSelect(phone, arguments);
      case 'BACK':
        return _shortcutSelect(phone, '0');
      case 'HELP':
        return _shortcutHelp();
      default:
        return mainMenu;
    }
  }

  Future<String> _shortcutBuy(String phone, String arguments) async {
    if (arguments.isEmpty) {
      await _saveSession(phone, 'BUY_SEARCH', {});
      return '🔎 Type item name to buy:\n(e.g. maize)';
    }
    final fields = _pipeFields(arguments);
    if (fields.length == 1) return _buySearch(phone, fields.single, {});
    if (fields.length != 2 || fields.first.isEmpty) {
      return '❌ Use: BFL BUY ITEM | QUANTITY';
    }
    return _shortcutProductAction(phone, '${fields.first}|${fields[1]}', 'buy');
  }

  Future<String> _shortcutProductAction(
    String phone,
    String arguments,
    String action,
  ) async {
    final fields = _pipeFields(arguments);
    final term = fields.isEmpty ? '' : fields.first;
    if (term.isEmpty) {
      await _saveSession(phone, 'BUY_SEARCH', {});
      return '🔎 Type item name to buy:\n(e.g. maize)';
    }
    final value = fields.length > 1 ? fields[1] : null;
    if (fields.length > 2 ||
        (value != null && value.isEmpty) ||
        (action == 'contact' && value != null)) {
      return switch (action) {
        'buy' => '❌ Use: BFL BUY ITEM | QUANTITY',
        'offer' => '❌ Use: BFL OFFER ITEM | PRICE',
        _ => '❌ Use: BFL CONTACT ITEM',
      };
    }
    if (action == 'buy' && value == null) {
      return _buySearch(phone, term, {});
    }
    if (action == 'offer' &&
        value != null &&
        _parsePositiveNumber(value) == null) {
      return getFriendlyError('ERR_NUMBER');
    }
    if (action == 'buy' && _parsePositiveNumber(value!) == null) {
      return getFriendlyError('ERR_NUMBER');
    }

    final products = await _findAvailableProducts(term);
    if (products.isEmpty) return getFriendlyError('ERR_EMPTY');
    if (products.length == 1) {
      return _completeShortcutProductAction(
        phone,
        products.single,
        action,
        value,
      );
    }
    final context = <String, dynamic>{
      'buy_products': products,
      'buy_page': 1,
      'matching_demand': null,
      'shortcut_action': action,
      'shortcut_value': value,
    };
    await _saveSession(phone, 'BUY_RESULTS', context);
    return '${_buildBuyResultsMenu(context)}\nReply BFL SELECT number.';
  }

  Future<String> _completeShortcutProductAction(
    String phone,
    Map<String, dynamic> product,
    String action,
    String? value,
  ) async {
    final productId = product['id']?.toString();
    if (productId == null || productId.isEmpty) {
      return getFriendlyError('ERR_EMPTY');
    }
    final currentProduct = await _getProduct(productId);
    if (currentProduct == null) return getFriendlyError('ERR_EMPTY');
    await _ensureUser(phone);
    final context = {'selected_product_id': productId};
    switch (action) {
      case 'buy':
        return _buyQuantity(phone, value!, context);
      case 'contact':
        return _requestSellerPhone(phone, currentProduct, context);
      case 'offer':
        if (value == null) {
          await _saveSession(phone, 'BUY_NEGOTIATE_PRICE', context);
          return 'Your offer price (UGX):';
        }
        return _buyNegotiatePrice(phone, value, context);
      default:
        return getFriendlyError('ERR_GENERIC');
    }
  }

  Future<String> _shortcutCoop(String phone, String arguments) async {
    if (arguments.isEmpty) {
      await _saveSession(phone, 'COOP_MENU', {'page': 1});
      return 'Co-operatives:\n1. View Co-operatives\n2. Register a Co-op\n0. Back';
    }
    final command = arguments.split(RegExp(r'\s+'));
    final verb = command.first.toUpperCase();
    if (verb == 'LIST' || verb == 'VIEW') {
      return _coopMenuInput(phone, '1', {'page': 1});
    }
    if (verb != 'REGISTER') {
      return '❌ Use: BFL COOP LIST or BFL COOP REGISTER NAME';
    }
    final details = arguments.substring(command.first.length).trim();
    if (details.isEmpty) return _coopMenuInput(phone, '2', {});
    final fields = _pipeFields(details);
    if (fields.length == 1) return _coopRegName(phone, fields.single, {});
    if (fields.length < 4 ||
        fields.length > 6 ||
        fields.take(4).any((e) => e.isEmpty)) {
      return '❌ Use: BFL COOP REGISTER NAME | DISTRICT | SUBCOUNTY | PARISH | DESCRIPTION | PHONE';
    }
    final districts = await _loadLocationOptions('lango_districts');
    final district = _findLocationByName(districts, fields[1]);
    if (district == null) return getFriendlyError('ERR_LOCATION');
    final subcounties = await _loadLocationOptions(
      'lango_subcounties',
      parentColumn: 'district_id',
      parentId: district['id'],
    );
    final subcounty = _findLocationByName(subcounties, fields[2]);
    if (subcounty == null) return getFriendlyError('ERR_LOCATION');
    final parishes = await _loadLocationOptions(
      'lango_parishes',
      parentColumn: 'subcounty_id',
      parentId: subcounty['id'],
    );
    final parish = _findLocationByName(parishes, fields[3]);
    if (parish == null) return getFriendlyError('ERR_LOCATION');

    await _ensureUser(phone);
    await GatewaySupabase.client.from('cooperatives').insert({
      'name': fields[0],
      'district': district['name'],
      'subcounty': subcounty['name'],
      'parish': parish['name'],
      'description': fields.length > 4 ? fields[4] : '',
      'contact_phone': fields.length == 6 && fields[5].isNotEmpty
          ? fields[5]
          : phone,
      'created_by_phone': phone,
    });
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Co-op registered.';
  }

  Future<String> _shortcutDemand(String phone, String arguments) async {
    if (arguments.isEmpty) {
      await _saveSession(phone, 'BULK_MENU', {'page': 1});
      return 'Bulk Demands:\n1. Post a Demand\n2. View Demands\n0. Back';
    }
    final command = arguments.split(RegExp(r'\s+'));
    final verb = command.first.toUpperCase();
    if (verb == 'LIST' || verb == 'VIEW') {
      return _bulkMenuInput(phone, '2', {'page': 1});
    }
    if (verb != 'POST' && verb != 'ADD') {
      return '❌ Use: BFL DEMAND LIST or BFL DEMAND POST DETAILS';
    }
    final details = arguments.substring(command.first.length).trim();
    if (details.isEmpty) return _bulkMenuInput(phone, '1', {});
    final fields = _pipeFields(details);
    if (fields.length > 5 || fields.first.isEmpty) {
      return '❌ Use: BFL DEMAND POST ITEM | QTY | UNIT | PRICE | DISTRICT';
    }
    if (fields.length > 1 &&
        fields[1].isNotEmpty &&
        _parsePositiveNumber(fields[1]) == null) {
      return getFriendlyError('ERR_NUMBER');
    }
    if (fields.length > 2 && fields[2].isEmpty) {
      return 'Unit?\n(e.g. KG, Bag)';
    }
    if (fields.length > 3 &&
        fields[3].isNotEmpty &&
        _parsePositiveNumber(fields[3]) == null) {
      return getFriendlyError('ERR_NUMBER');
    }
    final context = <String, dynamic>{};
    await _ensureUser(phone);
    final productPrompt = await _bulkPostProduct(phone, fields[0], context);
    if (fields.length == 1) return productPrompt;
    final quantityPrompt = await _bulkPostQty(phone, fields[1], context);
    if (fields.length == 2) return quantityPrompt;
    final unitPrompt = await _bulkPostUnit(phone, fields[2], context);
    if (fields.length == 3) return unitPrompt;
    if (fields.length == 5 && fields[4].isNotEmpty) {
      context['demand_district'] = fields[4];
    }
    return _bulkPostPrice(phone, fields[3], context);
  }

  Future<String> _shortcutAccount(String phone, String arguments) async {
    final command = arguments.toUpperCase();
    if (command.isEmpty) {
      await _saveSession(phone, 'MY_ACCOUNT', {});
      return _myAccountMenu();
    }
    if (command == 'LIST' || command == 'LISTINGS') {
      return _startMyListings(phone);
    }
    if (command == 'PIN RESET' || command == 'RESET') {
      await _saveSession(phone, 'AWAITING_RESET_PINS', {});
      return 'Reply with current PIN, new PIN (e.g. 1234,5678):';
    }
    final resetMatch = _pinResetCommandPattern.firstMatch(
      'BFL ACCOUNT ${arguments.trim()}',
    );
    if (resetMatch != null) {
      return _resetAccountPin(
        phone,
        resetMatch.group(1)!,
        resetMatch.group(2)!,
      );
    }
    if (command == 'DELETE') {
      await _saveSession(phone, 'AWAITING_DELETE_PIN', {});
      return 'Enter your 4-digit PIN to delete your account:';
    }
    final deleteMatch = RegExp(r'^DELETE\s+(\d{4})$').firstMatch(command);
    if (deleteMatch != null) {
      return _confirmDeleteAccount(phone, deleteMatch.group(1)!, {});
    }
    if (command.startsWith('DELETE ')) {
      return '❌ Use: BFL ACCOUNT DELETE or BFL ACCOUNT DELETE 1234';
    }
    return '❌ Use: BFL ACCOUNT, LISTINGS, PIN RESET, or DELETE';
  }

  Future<String> _shortcutItem(String phone, String arguments) async {
    if (arguments.isEmpty) return _startMyListings(phone);
    final separator = arguments.indexOf(RegExp(r'\s'));
    final action =
        (separator < 0 ? arguments : arguments.substring(0, separator))
            .toUpperCase();
    final details = separator < 0 ? '' : arguments.substring(separator).trim();
    switch (action) {
      case 'LIST':
      case 'GET':
      case 'SHOW':
        if (details.isEmpty) return _startMyListings(phone);
        return _shortcutReadItem(phone, details);
      case 'ADD':
        return _shortcutAddItem(phone, details);
      case 'UPDATE':
        return _shortcutUpdateItem(phone, details);
      case 'DELETE':
        return _shortcutDeleteItem(phone, details);
      default:
        return '❌ Use: BFL ITEM LIST, GET, ADD, UPDATE, or DELETE.';
    }
  }

  Future<String> _shortcutReadItem(String phone, String id) async {
    final productId = await _resolveOwnedItemId(phone, id);
    if (productId == null) return '❌ Item not found in your listings.';
    final product = await GatewaySupabase.client
        .from('products')
        .select(
          'id,name,category,byproducts,quantity_kg,unit,price_per_kg,district,subcounty,ward,show_seller_number,status,price_source',
        )
        .eq('id', productId)
        .eq('farmer_phone', phone)
        .maybeSingle();
    if (product == null) return '❌ Item not found in your listings.';
    return [
      '${product['name']} (${product['id']})',
      'Category: ${product['category'] ?? ''}',
      'Quantity: ${product['quantity_kg']} ${product['unit']}',
      'Price: ${product['price_per_kg']} UGX',
      'Location: ${product['ward']}, ${product['subcounty']}, ${product['district']}',
      'Byproducts: ${product['byproducts'] ?? ''}',
      'Show phone: ${product['show_seller_number'] == true ? 'YES' : 'NO'}',
      'Status: ${product['status']}',
      'Price source: ${product['price_source']}',
    ].join('\n');
  }

  Future<String> _shortcutAddItem(String phone, String details) async {
    final fields = _pipeFields(details);
    if (fields.length != 13 || !_isPin(fields.last)) {
      return '❌ Use: BFL ITEM ADD NAME | QTY | UNIT | PRICE | DISTRICT | SUBCOUNTY | PARISH | CATEGORY | BYPRODUCTS | SHOW_PHONE | PRICE_SOURCE | DESCRIPTION | PIN';
    }
    final quantity = _parsePositiveNumber(fields[1]);
    final price = _parsePositiveNumber(fields[3]);
    final showPhone = _parseShowPhone(fields[9]);
    final priceSource = _parsePriceSource(fields[10]);
    if (fields[0].isEmpty ||
        quantity == null ||
        price == null ||
        fields[2].isEmpty ||
        showPhone == null ||
        priceSource == null) {
      return '❌ Check item name, quantity, unit, price, and phone visibility.';
    }
    final verified = await _verifyItemPin(phone, fields.last);
    if (verified != true) return getFriendlyError('ERR_PIN');
    final location = await _resolveShortcutLocation(
      fields[4],
      fields[5],
      fields[6],
    );
    if (location == null) return getFriendlyError('ERR_LOCATION');
    final category = await GatewaySupabase.client
        .from('listing_categories')
        .select('id,name')
        .ilike('name', fields[7])
        .maybeSingle();
    if (category == null) return '❌ Category not found.';
    await GatewaySupabase.client.from('products').insert({
      'farmer_phone': phone,
      'name': fields[0],
      'quantity_kg': quantity,
      'unit': fields[2],
      'price_per_kg': price,
      'district': location['district'],
      'subcounty': location['subcounty'],
      'ward': location['ward'],
      'category': category['name'],
      'category_id': category['id'],
      'byproducts': fields[8].isEmpty || fields[8] == '-' ? null : fields[8],
      'show_seller_number': showPhone,
      'price_source': priceSource,
      'description': fields[11],
      'status': 'available',
    });
    return '✅ Item added.';
  }

  Future<String> _shortcutUpdateItem(String phone, String details) async {
    final fields = _pipeFields(details);
    if (fields.length != 4 ||
        fields[0].isEmpty ||
        fields[1].isEmpty ||
        fields[2].isEmpty ||
        !_isPin(fields[3])) {
      return '❌ Use: BFL ITEM UPDATE ID | FIELD | VALUE | PIN';
    }
    final verified = await _verifyItemPin(phone, fields[3]);
    if (verified != true) return getFriendlyError('ERR_PIN');
    final productId = await _resolveOwnedItemId(phone, fields[0]);
    if (productId == null) return '❌ Item not found in your listings.';
    final product = await _ownedItem(phone, productId);
    if (product == null) return '❌ Item not found in your listings.';
    final update = await _itemUpdate(fields[1], fields[2]);
    if (update == null) {
      return '❌ Fields: NAME, QTY, UNIT, PRICE, LOCATION, CATEGORY, BYPRODUCTS, SHOW_PHONE, STATUS, PRICE_SOURCE.';
    }
    await GatewaySupabase.client
        .from('products')
        .update(update)
        .eq('id', productId)
        .eq('farmer_phone', phone);
    return '✅ Item updated.';
  }

  Future<String> _shortcutDeleteItem(String phone, String details) async {
    final fields = _pipeFields(details);
    if (fields.length != 2 || fields[0].isEmpty || !_isPin(fields[1])) {
      return '❌ Use: BFL ITEM DELETE NUMBER | PIN';
    }
    final verified = await _verifyItemPin(phone, fields[1]);
    if (verified != true) return getFriendlyError('ERR_PIN');
    final productId = await _resolveOwnedItemId(phone, fields[0]);
    if (productId == null) {
      return '❌ Item not found in your listings.';
    }
    await _deleteOwnedItem(phone, productId);
    return '✅ Item deleted.';
  }

  Future<String> _reportShortcut(String phone, String arguments) async {
    final fields = _pipeFields(arguments);
    if (fields.length != 2 || fields[1].isEmpty || fields[1].length > 240) {
      return '❌ Use: BFL REPORT ITEM ID | REASON or BFL REPORT ACCOUNT PHONE | REASON';
    }
    final target = fields[0].split(RegExp(r'\s+'));
    if (target.length != 2 || target[1].isEmpty) {
      return '❌ Use: BFL REPORT ITEM ID | REASON or BFL REPORT ACCOUNT PHONE | REASON';
    }

    final targetType = target[0].toUpperCase();
    String? targetPhone;
    String? productId;
    if (targetType == 'ITEM' && _isUuid(target[1])) {
      final product = await GatewaySupabase.client
          .from('products')
          .select('id,farmer_phone')
          .eq('id', target[1])
          .maybeSingle();
      if (product == null) return '❌ Listing not found.';
      productId = product['id'].toString();
      targetPhone = product['farmer_phone']?.toString();
    } else if (targetType == 'ACCOUNT') {
      targetPhone = _normalizeReportPhone(target[1]);
      if (targetPhone == null) return '❌ Enter a valid account phone number.';
      if (targetPhone == phone) return '❌ You cannot report your own account.';
      final user = await _user(targetPhone, columns: 'phone');
      if (user == null) return '❌ Account not found.';
    } else {
      return '❌ Report an item by ID or an account by phone number.';
    }
    if (targetPhone == phone) {
      return targetType == 'ITEM'
          ? '❌ You cannot report your own listing.'
          : '❌ You cannot report your own account.';
    }

    await GatewaySupabase.client.from('moderation_reports').insert({
      'target_type': targetType.toLowerCase(),
      'target_product_id': productId,
      'target_phone': targetPhone,
      'reported_by_phone': phone,
      'reason': fields[1],
    });
    return '✅ Report submitted for admin review.';
  }

  String? _normalizeReportPhone(String value) {
    final input = value.trim();
    if (!RegExp(r'^[+0-9()\s-]+$').hasMatch(input)) return null;
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 9 || digits.length > 15) return null;
    if (input.startsWith('+')) return '+$digits';
    if (digits.startsWith('00')) return '+${digits.substring(2)}';
    if (digits.startsWith('0')) return '+256${digits.substring(1)}';
    if (digits.startsWith('256')) return '+$digits';
    return '+256$digits';
  }

  Future<String?> _resolveOwnedItemId(String phone, String locator) async {
    final normalized = locator.trim();
    if (_isUuid(normalized)) {
      return await _ownedItem(phone, normalized) == null ? null : normalized;
    }
    final index = int.tryParse(normalized);
    if (index == null || index < 1) return null;
    final session = await GatewaySupabase.client
        .from('sessions')
        .select('current_menu,context_data')
        .eq('phone', phone)
        .maybeSingle();
    if (session == null || session['current_menu'] != 'MY_LISTINGS') {
      return null;
    }
    final context = _context(session['context_data']);
    final ids = ((context['my_listings'] as List<dynamic>?) ?? const [])
        .map((id) => id.toString())
        .toList();
    if (index > ids.length) return null;
    final id = ids[index - 1];
    return await _ownedItem(phone, id) == null ? null : id;
  }

  Future<Map<String, dynamic>?> _ownedItem(String phone, String id) async {
    final row = await GatewaySupabase.client
        .from('products')
        .select('id')
        .eq('id', id)
        .eq('farmer_phone', phone)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> _deleteOwnedItem(String phone, String id) async {
    await GatewaySupabase.client.from('orders').delete().eq('product_id', id);
    await GatewaySupabase.client
        .from('products')
        .delete()
        .eq('id', id)
        .eq('farmer_phone', phone);
  }

  Future<bool?> _verifyItemPin(String phone, String pin) async {
    final user = await _user(phone, columns: 'pin');
    if (user == null || user['pin'] == null) return null;
    final result = await GatewaySupabase.client.rpc(
      'verify_market_pin',
      params: {'p_phone': phone, 'p_pin': pin},
    );
    return result is bool ? result : null;
  }

  Future<Map<String, dynamic>?> _itemUpdate(String field, String value) async {
    switch (field.trim().toUpperCase()) {
      case 'NAME':
        return value.trim().isEmpty ? null : {'name': value.trim()};
      case 'QTY':
      case 'QUANTITY':
        final quantity = _parsePositiveNumber(value);
        return quantity == null ? null : {'quantity_kg': quantity};
      case 'UNIT':
        return value.trim().isEmpty ? null : {'unit': value.trim()};
      case 'PRICE':
        final price = _parsePositiveNumber(value);
        return price == null ? null : {'price_per_kg': price};
      case 'LOCATION':
        final locationParts = value.split(',').map((part) => part.trim());
        if (locationParts.length != 3 ||
            locationParts.any((part) => part.isEmpty)) {
          return null;
        }
        final location = await _resolveShortcutLocation(
          locationParts.elementAt(0),
          locationParts.elementAt(1),
          locationParts.elementAt(2),
        );
        return location == null
            ? null
            : {
                'district': location['district'],
                'subcounty': location['subcounty'],
                'ward': location['ward'],
              };
      case 'CATEGORY':
        final category = await GatewaySupabase.client
            .from('listing_categories')
            .select('id,name')
            .ilike('name', value.trim())
            .maybeSingle();
        return category == null
            ? null
            : {'category': category['name'], 'category_id': category['id']};
      case 'BYPRODUCTS':
        return {
          'byproducts': value.trim().isEmpty || value.trim() == '-'
              ? null
              : value.trim(),
        };
      case 'SHOW_PHONE':
        final showPhone = _parseShowPhone(value);
        return showPhone == null ? null : {'show_seller_number': showPhone};
      case 'STATUS':
        final status = value.trim().toLowerCase();
        return const {'available', 'sold'}.contains(status)
            ? {'status': status}
            : null;
      case 'PRICE_SOURCE':
        final source = _parsePriceSource(value);
        return source == null ? null : {'price_source': source};
      case 'DESCRIPTION':
        return {'description': value.trim()};
      default:
        return null;
    }
  }

  Future<Map<String, dynamic>?> _resolveShortcutLocation(
    String district,
    String subcounty,
    String parish,
  ) async {
    final resolved = await GatewaySupabase.client.rpc(
      'resolve_lango_location',
      params: {'input_text': '$district, $subcounty, $parish'},
    );
    return _resolvedLocation(resolved);
  }

  bool? _parseShowPhone(String value) {
    switch (value.trim().toUpperCase()) {
      case 'YES':
      case 'Y':
      case '1':
        return true;
      case 'NO':
      case 'N':
      case '0':
        return false;
      default:
        return null;
    }
  }

  String? _parsePriceSource(String value) {
    final source = value.trim().toLowerCase();
    return switch (source) {
      'farmgate' => 'Farmgate',
      'wholesale' => 'Wholesale',
      'retail' => 'Retail',
      _ => null,
    };
  }

  bool _isUuid(String value) => RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  ).hasMatch(value);

  Future<String> _shortcutSelect(String phone, String selection) async {
    if (selection.isEmpty) return '❌ Use: BFL SELECT NUMBER';
    final session = await GatewaySupabase.client
        .from('sessions')
        .select('current_menu,context_data')
        .eq('phone', phone)
        .maybeSingle();
    if (session == null) return mainMenu;
    final menu = session['current_menu'] as String? ?? 'MAIN_MENU';
    final context = _context(session['context_data']);
    if (selection == '0' && menu != 'MAIN_MENU') {
      if (menu == 'AWAITING_PIN' || menu == 'PIN_SETUP') {
        await _saveSession(phone, 'MAIN_MENU', {});
        return mainMenu;
      }
      if (menu == 'AWAITING_DELETE_PIN' ||
          menu == 'AWAITING_DELETE_PRODUCT_PIN' ||
          menu == 'AWAITING_RESET_PINS' ||
          menu == 'MY_LISTINGS' ||
          menu == 'CONFIRM_DELETE_PRODUCT') {
        await _saveSession(phone, 'MY_ACCOUNT', {});
        return _myAccountMenu();
      }
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    return _dispatch(phone, menu, selection, context);
  }

  String _shortcutHelp() => SmsFormatter.enforceLimit(
    'BFL BUY ITEM | QTY\n'
    'BFL CONTACT ITEM / OFFER ITEM | PRICE\n'
    'BFL SELL NAME QTY UNIT PRICE LOCATION PIN\n'
    'BFL COOP LIST / REGISTER NAME\n'
    'BFL DEMAND LIST / POST ITEM|QTY|UNIT|PRICE\n'
    'BFL ACCOUNT DELETE PIN / PIN RESET OLD,NEW\n'
    'BFL ITEM LIST/GET/ADD/UPDATE/DELETE\n'
    'BFL REPORT ITEM/ACCOUNT ID | REASON\n'
    'BFL SELECT NUMBER',
  );

  List<String> _pipeFields(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return <String>[];
    final separator = normalized.contains('|') ? '|' : ',';
    return normalized.split(separator).map((field) => field.trim()).toList();
  }

  Future<String> _dispatch(
    String phone,
    String menu,
    String input,
    Map<String, dynamic> context,
  ) async {
    switch (menu) {
      case 'MAIN_MENU':
        return _mainMenuInput(phone, input);
      case 'BUY_SEARCH':
        return _buySearch(phone, input, context);
      case 'BUY_RESULTS':
        return _buyResultsInput(phone, input, context);
      case 'BUY_ACTION':
        return _buyAction(phone, input, context);
      case 'BUY_QTY':
        return _buyQuantity(phone, input, context);
      case 'BUY_NEGOTIATE_PRICE':
        return _buyNegotiatePrice(phone, input, context);
      case 'BUY_SHOPFRONT_PAGINATED':
        return _buyShopfrontPaginated(phone, input, context);
      case 'SELL_CATEGORY':
        return _sellCategory(phone, input, context);
      case 'SELL_PIN':
        return _sellPin(phone, input);
      case 'SELL_ITEM_NAME':
        return _sellItemName(phone, input, context);
      case 'SELL_BYPRODUCTS':
        return _sellByproducts(phone, input, context);
      case 'SELL_QTY':
        return _sellQuantity(phone, input, context);
      case 'SELL_UNIT':
        return _sellUnit(phone, input, context);
      case 'SELL_PRICE':
        return _sellPrice(phone, input, context);
      case 'SELL_PRIVACY':
        return _sellPrivacy(phone, input, context);
      case 'SELL_DISTRICT':
        return _sellDistrict(phone, input, context);
      case 'SELL_SUBCOUNTY':
        return _sellSubcounty(phone, input, context);
      case 'SELL_PARISH':
        return _sellParish(phone, input, context);
      case 'COOP_MENU':
        return _coopMenuInput(phone, input, context);
      case 'COOP_LIST':
        return _coopListInput(phone, input, context);
      case 'COOP_DETAILS':
        return _coopDetailsInput(phone, input, context);
      case 'COOP_REG_NAME':
        return _coopRegName(phone, input, context);
      case 'COOP_REG_DISTRICT':
        return _coopRegDistrict(phone, input, context);
      case 'COOP_REG_SUBCOUNTY':
        return _coopRegSubcounty(phone, input, context);
      case 'COOP_REG_PARISH':
        return _coopRegParish(phone, input, context);
      case 'COOP_REG_DESC':
        return _coopRegDesc(phone, input, context);
      case 'COOP_REG_CONTACT':
        return _coopRegContact(phone, input, context);
      case 'BULK_MENU':
        return _bulkMenuInput(phone, input, context);
      case 'BULK_POST_PRODUCT':
        return _bulkPostProduct(phone, input, context);
      case 'BULK_POST_QTY':
        return _bulkPostQty(phone, input, context);
      case 'BULK_POST_UNIT':
        return _bulkPostUnit(phone, input, context);
      case 'BULK_POST_PRICE':
        return _bulkPostPrice(phone, input, context);
      case 'BULK_VIEW':
        return _bulkViewInput(phone, input, context);
      case 'BULK_DETAILS':
        return _bulkDetailsInput(phone, input, context);
      case 'MY_ACCOUNT':
        return _myAccountInput(phone, input);
      case 'MY_LISTINGS':
        return _myListingsInput(phone, input, context);
      case 'CONFIRM_DELETE_PRODUCT':
        return _confirmDeleteProduct(phone, input, context);
      case 'AWAITING_DELETE_PRODUCT_PIN':
        return _deleteProductWithPin(phone, input, context);
      case 'AWAITING_DELETE_PIN':
        return _confirmDeleteAccount(phone, input, context);
      case 'AWAITING_RESET_PINS':
        return _completePinReset(phone, input);
      case 'AWAITING_PIN':
        return _authenticate(phone, input, context);
      case 'PIN_SETUP':
        return _setInitialPin(phone, input, context);
      case 'REG_NAME':
        return _registrationName(phone, input);
      case 'REG_PIN':
        return _registrationPin(phone, input, context);
      case 'REG_DISTRICT':
        return _registrationDistrict(phone, input, context);
      case 'REG_SUBCOUNTY':
        return _registrationSubcounty(phone, input, context);
      case 'REG_PARISH':
        return _registrationParish(phone, input, context);
      case 'ACCOUNT_MENU':
        return _accountMenuInput(phone, input);
      default:
        await _saveSession(phone, 'MAIN_MENU', {});
        return mainMenu;
    }
  }

  Future<Map<String, dynamic>?> _user(
    String phone, {
    String columns = '*',
  }) async {
    return GatewaySupabase.client
        .from('users')
        .select(columns)
        .eq('phone', phone)
        .maybeSingle();
  }

  Future<void> _ensureUser(String phone) async {
    await GatewaySupabase.client
        .from('users')
        .upsert(
          {'phone': phone, 'role': 'user'},
          onConflict: 'phone',
          ignoreDuplicates: true,
        );
  }

  Future<String> _mainMenuInput(String phone, String input) async {
    switch (input) {
      case '1':
        await _saveSession(phone, 'BUY_SEARCH', {});
        return '🔎 Type item name to buy:\n(e.g. maize)';
      case '2':
        return _startSellFlow(phone);
      case '3':
        await _saveSession(phone, 'COOP_MENU', {'page': 1});
        return 'Co-operatives:\n1. View Co-operatives\n2. Register a Co-op\n0. Back';
      case '4':
        await _saveSession(phone, 'BULK_MENU', {'page': 1});
        return 'Bulk Demands:\n1. Post a Demand\n2. View Demands\n0. Back';
      case '5':
        await _saveSession(phone, 'MY_ACCOUNT', {});
        return _myAccountMenu();
      default:
        return mainMenu;
    }
  }

  // --- BUY / SEARCH ---
  Future<String> _buySearch(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final term = input.trim();
    if (term.isEmpty) return '🔎 Type item name to buy:\n(e.g. maize)';

    final products = await _findAvailableProducts(term);
    final user = await _user(phone, columns: 'district');
    final district = user?['district']?.toString();
    var demandQuery = GatewaySupabase.client
        .from('bulk_demands')
        .select(
          'id,product_name,quantity,unit,target_price,district,buyer_phone',
        )
        .eq('status', 'active')
        .ilike('product_name', '%$term%');
    if (district != null && district.isNotEmpty) {
      demandQuery = demandQuery.eq('district', district);
    }
    final demandRows = await demandQuery
        .order('created_at', ascending: false)
        .limit(1);
    final matchingDemand = demandRows.isEmpty
        ? null
        : Map<String, dynamic>.from(demandRows.first);

    if (products.isEmpty && matchingDemand == null) {
      return getFriendlyError('ERR_EMPTY');
    }

    context['search_term'] = term;
    context['buy_products'] = products;
    context['buy_page'] = 1;
    context['matching_demand'] = matchingDemand;
    await _saveSession(phone, 'BUY_RESULTS', context);
    return _buildBuyResultsMenu(context);
  }

  Future<List<Map<String, dynamic>>> _findAvailableProducts(String term) async {
    final rows = await GatewaySupabase.client
        .from('products')
        .select(
          'id,name,quantity_kg,price_per_kg,unit,status,category,category_id,farmer_phone,ward,subcounty,district,show_seller_number,farmer:users!products_farmer_phone_fkey!inner(is_blocked)',
        )
        .eq('status', 'available')
        .eq('is_blocked', false)
        .eq('farmer.is_blocked', false)
        .ilike('name', '%$term%')
        .order('category')
        .order('name')
        .limit(30);
    return rows.cast<Map<String, dynamic>>();
  }

  String _buildBuyResultsMenu(Map<String, dynamic> context) {
    final products = ((context['buy_products'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final page = (context['buy_page'] as num?)?.toInt() ?? 1;
    final totalPages = products.isEmpty ? 1 : ((products.length - 1) ~/ 3) + 1;
    context['buy_total_pages'] = totalPages;
    final start = (page - 1) * 3;
    final end = (start + 3) > products.length ? products.length : (start + 3);
    final pageItems = products.isEmpty
        ? <Map<String, dynamic>>[]
        : products.sublist(start, end);

    final lines = <String>['Results $page/$totalPages:'];
    String? lastCategory;
    for (var i = 0; i < pageItems.length; i++) {
      final p = pageItems[i];
      final cat = (p['category'] ?? 'Items').toString();
      if (cat != lastCategory) {
        lines.add('[${_short(cat, 10)}]');
        lastCategory = cat;
      }
      final name = _short(p['name']?.toString() ?? 'Item', 15);
      final qty = _fmtQty((p['quantity_kg'] as num?)?.toDouble() ?? 0);
      final unit = _short(p['unit']?.toString() ?? 'KG', 4);
      final price = _fmtMoney((p['price_per_kg'] as num?)?.toDouble() ?? 0);
      lines.add('${i + 1}. $name $qty$unit $price');
    }
    final demand = context['matching_demand'];
    if (demand is Map) {
      final d = Map<String, dynamic>.from(demand);
      final dname = _short(d['product_name']?.toString() ?? 'Item', 10);
      final dqty = _fmtQty((d['quantity'] as num?)?.toDouble() ?? 0);
      final dunit = _short(d['unit']?.toString() ?? 'KG', 4);
      final dprice = _fmtMoney((d['target_price'] as num?)?.toDouble() ?? 0);
      lines.add('⚠️ Need $dqty$dunit $dname@$dprice');
      lines.add('9. Demand details');
    }
    if (page < totalPages) lines.add('99. Next');
    if (page > 1) lines.add('98. Prev');
    lines.add('0. Back');
    final text = lines.join('\n');
    return SmsFormatter.enforceLimit(text);
  }

  Future<String> _buyResultsInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final page = (context['buy_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['buy_total_pages'] as num?)?.toInt() ?? 1;
    final products = ((context['buy_products'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    if (input == '99' && page < totalPages) {
      context['buy_page'] = page + 1;
      await _saveSession(phone, 'BUY_RESULTS', context);
      return _buildBuyResultsMenu(context);
    }
    if (input == '98' && page > 1) {
      context['buy_page'] = page - 1;
      await _saveSession(phone, 'BUY_RESULTS', context);
      return _buildBuyResultsMenu(context);
    }
    if (input == '9' && context['matching_demand'] is Map) {
      final d = Map<String, dynamic>.from(context['matching_demand'] as Map);
      context['selected_demand'] = d;
      await _saveSession(phone, 'BULK_DETAILS', context);
      return _demandDetailsText(d);
    }

    final selection = int.tryParse(input);
    if (selection == null) return _buildBuyResultsMenu(context);
    final start = (page - 1) * 3;
    final idx = start + (selection - 1);
    if (idx < 0 || idx >= products.length || selection < 1 || selection > 3) {
      return _buildBuyResultsMenu(context);
    }
    final product = products[idx];
    final id = product['id']?.toString();
    if (id == null) return getFriendlyError('ERR_EMPTY');
    final shortcutAction = context['shortcut_action']?.toString();
    if (shortcutAction != null) {
      return _completeShortcutProductAction(
        phone,
        product,
        shortcutAction,
        context['shortcut_value']?.toString(),
      );
    }
    await _saveSession(phone, 'BUY_ACTION', {'selected_product_id': id});
    return _formatBuyActionMenu(product);
  }

  String _demandDetailsText(Map<String, dynamic> d) {
    final name = _short(d['product_name']?.toString() ?? 'Item', 15);
    final qty = _fmtQty((d['quantity'] as num?)?.toDouble() ?? 0);
    final unit = _short(d['unit']?.toString() ?? 'KG', 4);
    final price = _fmtMoney((d['target_price'] as num?)?.toDouble() ?? 0);
    final buyer = d['buyer_phone']?.toString() ?? '';
    final district = _short(d['district']?.toString() ?? '', 12);
    final lines = <String>['Demand:', '$name $qty$unit', '@ $price UGX'];
    if (district.isNotEmpty) lines.add('Loc: $district');
    if (buyer.isNotEmpty) lines.add('Call: $buyer');
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  String _formatBuyActionMenu(Map<String, dynamic> product) {
    final id = product['id']?.toString() ?? '';
    final name = _short(product['name']?.toString() ?? 'Item', 15);
    final qty = _fmtQty((product['quantity_kg'] as num?)?.toDouble() ?? 0);
    final unit = _short(product['unit']?.toString() ?? 'KG', 4);
    final price = _fmtMoney((product['price_per_kg'] as num?)?.toDouble() ?? 0);
    return SmsFormatter.enforceLimit(
      'Found:\n$name $qty$unit @$price\nID: $id\n1. Buy\n2. Offer\n3. Phone\n4. Shop\n0. Back',
    );
  }

  String _formatSelectedActionMenu(String name) {
    final short = _short(name, 15);
    return 'Selected:\n$short\n1. Buy\n2. Offer\n3. Phone\n4. Shop\n0. Back';
  }

  Future<Map<String, dynamic>?> _getProduct(String id) async {
    final row = await GatewaySupabase.client
        .from('products')
        .select(
          'id,farmer_phone,name,quantity_kg,price_per_kg,unit,status,show_seller_number,category,category_id,ward,subcounty,district,byproducts,farmer:users!products_farmer_phone_fkey!inner(is_blocked)',
        )
        .eq('id', id)
        .eq('is_blocked', false)
        .eq('farmer.is_blocked', false)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<String> _buyAction(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final selectedId = context['selected_product_id']?.toString();
    if (selectedId == null || selectedId.isEmpty) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    final product = await _getProduct(selectedId);
    if (product == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return getFriendlyError('ERR_EMPTY');
    }
    await _ensureUser(phone);

    switch (input) {
      case '1':
        await _saveSession(phone, 'BUY_QTY', context);
        return 'How many to buy?\nReply with number.';
      case '2':
        await _saveSession(phone, 'BUY_NEGOTIATE_PRICE', context);
        return 'Your offer price (UGX):';
      case '3':
        return _requestSellerPhone(phone, product, context);
      case '4':
        return _startShopfront(phone, product);
      default:
        return _formatBuyActionMenu(product);
    }
  }

  Future<String> _buyQuantity(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final selectedId = context['selected_product_id']?.toString();
    final product = selectedId == null ? null : await _getProduct(selectedId);
    if (selectedId == null || product == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    final quantity = _parsePositiveNumber(input);
    if (quantity == null) return getFriendlyError('ERR_NUMBER');

    final available = (product['quantity_kg'] as num?)?.toDouble() ?? 0;
    final status = product['status']?.toString();
    if (status != 'available' || quantity > available) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return '❌ Not enough available.\nReply BFL to start.';
    }
    final price = (product['price_per_kg'] as num?)?.toDouble() ?? 0;
    final total = double.parse((quantity * price).toStringAsFixed(2));
    final sellerPhone = product['farmer_phone']?.toString() ?? '';
    final unit = product['unit']?.toString() ?? 'KG';
    final name = product['name']?.toString() ?? 'Item';

    await GatewaySupabase.client.from('orders').insert({
      'buyer_phone': phone,
      'product_id': selectedId,
      'quantity_kg': quantity,
      'total_price': total,
      'status': 'pending',
      'request_type': 'order',
      'seller_phone': sellerPhone,
    });
    final remaining = double.parse((available - quantity).toStringAsFixed(2));
    await GatewaySupabase.client
        .from('products')
        .update({
          'quantity_kg': remaining,
          'status': remaining <= 0 ? 'sold' : 'available',
        })
        .eq('id', selectedId);

    if (sellerPhone.isNotEmpty) {
      await _notify(
        sellerPhone,
        '✅ New order:\n${_short(name, 15)} ${_fmtQty(quantity)}$unit\nBuyer:$phone\nTotal:${_fmtMoney(total)}',
      );
    }
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Order sent.\n${_short(name, 15)} ${_fmtQty(quantity)}$unit';
  }

  Future<String> _buyNegotiatePrice(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final selectedId = context['selected_product_id']?.toString();
    final product = selectedId == null ? null : await _getProduct(selectedId);
    if (selectedId == null || product == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    final offer = _parsePositiveNumber(input);
    if (offer == null) return getFriendlyError('ERR_NUMBER');
    final sellerPhone = product['farmer_phone']?.toString() ?? '';
    final name = product['name']?.toString() ?? 'Item';
    final unit = product['unit']?.toString() ?? 'KG';

    await GatewaySupabase.client.from('orders').insert({
      'buyer_phone': phone,
      'product_id': selectedId,
      'status': 'negotiating',
      'request_type': 'negotiate',
      'offered_price': offer,
      'seller_phone': sellerPhone,
    });

    if (sellerPhone.isNotEmpty) {
      await _notify(
        sellerPhone,
        '⚠️ Offer ${_short(name, 12)}\n${_fmtMoney(offer)}/$unit by $phone\nReply 1 to Accept',
      );
    }
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Offer sent to seller.';
  }

  Future<String> _requestSellerPhone(
    String phone,
    Map<String, dynamic> product,
    Map<String, dynamic> context,
  ) async {
    final show = product['show_seller_number'] == true;
    final sellerPhone = product['farmer_phone']?.toString() ?? '';
    final selectedId = product['id']?.toString();
    if (show) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return sellerPhone.isEmpty
          ? '❌ No phone available.'
          : '✅ Seller phone:\n$sellerPhone';
    }
    if (selectedId == null || selectedId.isEmpty) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    await GatewaySupabase.client.from('orders').insert({
      'buyer_phone': phone,
      'product_id': selectedId,
      'status': 'pending',
      'request_type': 'request_contact',
      'seller_phone': sellerPhone,
    });
    final name = product['name']?.toString() ?? 'item';
    if (sellerPhone.isNotEmpty) {
      await _notify(
        sellerPhone,
        '⚠️ Phone request ${_short(name, 12)}\nBuyer $phone\nReply 1 to Approve',
      );
    }
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Request sent to seller.';
  }

  Future<String> _startShopfront(
    String phone,
    Map<String, dynamic> selectedProduct,
  ) async {
    final sellerPhone = selectedProduct['farmer_phone']?.toString() ?? '';
    if (sellerPhone.isEmpty) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    final rows = await GatewaySupabase.client
        .from('products')
        .select('id,farmer:users!products_farmer_phone_fkey!inner(is_blocked)')
        .eq('farmer_phone', sellerPhone)
        .eq('status', 'available')
        .eq('is_blocked', false)
        .eq('farmer.is_blocked', false)
        .order('created_at', ascending: false);
    final ids = rows
        .cast<Map<String, dynamic>>()
        .map((p) => p['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();
    if (ids.isEmpty) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return getFriendlyError('ERR_EMPTY');
    }
    final totalPages = ((ids.length - 1) ~/ 3) + 1;
    final context = <String, dynamic>{
      'seller_phone': sellerPhone,
      'current_page': 1,
      'total_pages': totalPages,
      'shopfront_items': ids,
    };
    await _saveSession(phone, 'BUY_SHOPFRONT_PAGINATED', context);
    return _buildShopfrontMenu(context);
  }

  Future<String> _buildShopfrontMenu(Map<String, dynamic> context) async {
    final currentPage = (context['current_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['total_pages'] as num?)?.toInt() ?? 1;
    final ids = ((context['shopfront_items'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();
    if (ids.isEmpty) return getFriendlyError('ERR_EMPTY');
    final start = (currentPage - 1) * 3;
    final end = (start + 3) > ids.length ? ids.length : (start + 3);
    final pageIds = ids.sublist(start, end);
    final rows = await GatewaySupabase.client
        .from('products')
        .select(
          'id,name,price_per_kg,quantity_kg,unit,farmer:users!products_farmer_phone_fkey!inner(is_blocked)',
        )
        .inFilter('id', pageIds)
        .eq('is_blocked', false)
        .eq('farmer.is_blocked', false);
    final byId = {
      for (final row in rows.cast<Map<String, dynamic>>())
        row['id'].toString(): row,
    };
    final lines = <String>['Shop $currentPage/$totalPages:'];
    for (var i = 0; i < pageIds.length; i++) {
      final item = byId[pageIds[i]];
      if (item == null) continue;
      final name = _short(item['name']?.toString() ?? 'Item', 15);
      final price = _fmtMoney((item['price_per_kg'] as num?)?.toDouble() ?? 0);
      lines.add('${i + 1}. $name $price');
    }
    if (currentPage < totalPages) lines.add('99. Next');
    if (currentPage > 1) lines.add('98. Prev');
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  Future<String> _buyShopfrontPaginated(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final currentPage = (context['current_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['total_pages'] as num?)?.toInt() ?? 1;
    final ids = ((context['shopfront_items'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();

    if (input == '99' && currentPage < totalPages) {
      context['current_page'] = currentPage + 1;
      await _saveSession(phone, 'BUY_SHOPFRONT_PAGINATED', context);
      return _buildShopfrontMenu(context);
    }
    if (input == '98' && currentPage > 1) {
      context['current_page'] = currentPage - 1;
      await _saveSession(phone, 'BUY_SHOPFRONT_PAGINATED', context);
      return _buildShopfrontMenu(context);
    }
    final selection = int.tryParse(input);
    if (selection == null) return _buildShopfrontMenu(context);
    final start = (currentPage - 1) * 3;
    final pageCount = ids.isEmpty
        ? 0
        : ((start + 3) > ids.length ? ids.length - start : 3);
    if (selection < 1 || selection > pageCount) {
      return _buildShopfrontMenu(context);
    }
    final productId = ids[start + (selection - 1)];
    final product = await _getProduct(productId);
    if (product == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return getFriendlyError('ERR_EMPTY');
    }
    await _saveSession(phone, 'BUY_ACTION', {'selected_product_id': productId});
    return _formatSelectedActionMenu(product['name']?.toString() ?? 'Item');
  }

  // --- SELL (dynamic categories) ---
  Future<String> _startSellFlow(String phone) async {
    await _saveSession(phone, 'SELL_PIN', {});
    return 'Enter your 4-digit PIN to create a listing:';
  }

  Future<String> _sellPin(String phone, String input) async {
    if (!_isPin(input)) return getFriendlyError('ERR_PIN');
    final verified = await _verifyItemPin(phone, input);
    if (verified != true) return getFriendlyError('ERR_PIN');
    await _ensureUser(phone);
    final rows = await GatewaySupabase.client
        .from('listing_categories')
        .select('id,name,requires_quantity,requires_byproducts,sort_order')
        .order('sort_order')
        .limit(9);
    final categories = rows.cast<Map<String, dynamic>>();
    if (categories.isEmpty) {
      return '❌ Categories not ready.\nReply 0 to go back.';
    }
    await _saveSession(phone, 'SELL_CATEGORY', {'categories': categories});
    return _sellCategoryMenu(categories);
  }

  String _sellCategoryMenu(List<Map<String, dynamic>> categories) {
    final lines = <String>['What are you selling?'];
    for (var i = 0; i < categories.length && i < 5; i++) {
      lines.add(
        '${i + 1}. ${_short(categories[i]['name']?.toString() ?? 'Item', 18)}',
      );
    }
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  Future<String> _sellCategory(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final categories = ((context['categories'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (categories.isEmpty) return _startSellFlow(phone);
    final sel = int.tryParse(input);
    if (sel == null || sel < 1 || sel > categories.length) {
      return _sellCategoryMenu(categories);
    }
    final cat = categories[sel - 1];
    context['category_id'] = cat['id']?.toString();
    context['category_name'] = cat['name']?.toString();
    context['requires_quantity'] = cat['requires_quantity'] == true;
    context['requires_byproducts'] = cat['requires_byproducts'] == true;
    await _saveSession(phone, 'SELL_ITEM_NAME', context);
    final cname = (cat['name']?.toString() ?? '').toLowerCase();
    if (cname == 'livestock') {
      return 'Animal name?\n(e.g. Goats)';
    }
    if (cname == 'services' || cname == 'jobs') {
      return 'Service/Job name?\n(e.g. Ploughing)';
    }
    return 'Item name?\n(e.g. Maize)';
  }

  Future<String> _sellItemName(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final name = input.trim();
    if (name.isEmpty) return '❌ Please enter a name.';
    context['name'] = name;
    final requiresByproducts = context['requires_byproducts'] == true;
    final requiresQuantity = context['requires_quantity'] == true;
    if (requiresByproducts) {
      await _saveSession(phone, 'SELL_BYPRODUCTS', context);
      return 'Byproducts?\n(e.g. Manure)\nReply 0 if none.';
    }
    if (requiresQuantity) {
      await _saveSession(phone, 'SELL_QTY', context);
      return 'How many?\nReply with number.';
    }
    context['quantity_kg'] = 1.0;
    context['unit'] = 'service';
    await _saveSession(phone, 'SELL_PRICE', context);
    return 'Flat price (UGX)?';
  }

  Future<String> _sellByproducts(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final text = input.trim();
    context['byproducts'] = (text == '0' || text.isEmpty) ? null : text;
    await _saveSession(phone, 'SELL_QTY', context);
    return 'How many?\nReply with number.';
  }

  Future<String> _sellQuantity(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final qty = _parsePositiveNumber(input);
    if (qty == null) return getFriendlyError('ERR_NUMBER');
    context['quantity_kg'] = qty;
    await _saveSession(phone, 'SELL_UNIT', context);
    return 'Unit?\n1.KG 2.Bag 3.Litre\n4.Head 5.Other';
  }

  Future<String> _sellUnit(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final unit = switch (input) {
      '1' => 'KG',
      '2' => 'Bag',
      '3' => 'Litre',
      '4' => 'Head',
      '5' => 'Unit',
      _ => null,
    };
    if (unit == null) {
      return 'Unit?\n1.KG 2.Bag 3.Litre\n4.Head 5.Other';
    }
    context['unit'] = unit;
    await _saveSession(phone, 'SELL_PRICE', context);
    return 'Price per $unit (UGX)?';
  }

  Future<String> _sellPrice(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final price = _parsePositiveNumber(input);
    if (price == null) return getFriendlyError('ERR_NUMBER');
    context['price_per_kg'] = price;
    await _saveSession(phone, 'SELL_PRIVACY', context);
    return 'Show phone to buyers?\n1. Yes\n2. No';
  }

  Future<String> _sellPrivacy(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final show = switch (input) {
      '1' => true,
      '2' => false,
      _ => null,
    };
    if (show == null) return 'Show phone to buyers?\n1. Yes\n2. No';
    context['show_seller_number'] = show;
    return _beginLocationFlow(
      phone,
      'SELL_DISTRICT',
      context,
      prompt: 'Select district:',
    );
  }

  Future<String> _sellDistrict(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final district = _selectedOption(context, input);
    if (district == null) {
      return _numberedOptions('Select district:', _locationOptions(context));
    }
    context['district'] = district['name'];
    final subcounties = await _loadLocationOptions(
      'lango_subcounties',
      parentColumn: 'district_id',
      parentId: district['id'],
    );
    if (subcounties.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = subcounties;
    await _saveSession(phone, 'SELL_SUBCOUNTY', context);
    return _numberedOptions('Select subcounty:', subcounties);
  }

  Future<String> _sellSubcounty(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final subcounty = _selectedOption(context, input);
    if (subcounty == null) {
      return _numberedOptions('Select subcounty:', _locationOptions(context));
    }
    context['subcounty'] = subcounty['name'];
    final parishes = await _loadLocationOptions(
      'lango_parishes',
      parentColumn: 'subcounty_id',
      parentId: subcounty['id'],
    );
    if (parishes.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = parishes;
    await _saveSession(phone, 'SELL_PARISH', context);
    return _numberedOptions('Select parish:', parishes);
  }

  Future<String> _sellParish(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final parish = _selectedOption(context, input);
    if (parish == null) {
      return _numberedOptions('Select parish:', _locationOptions(context));
    }
    final name = context['name']?.toString();
    final categoryId = context['category_id']?.toString();
    final categoryName = context['category_name']?.toString();
    final quantity = (context['quantity_kg'] as num?)?.toDouble();
    final price = (context['price_per_kg'] as num?)?.toDouble();
    final unit = context['unit']?.toString() ?? 'KG';
    final district = context['district']?.toString();
    final subcounty = context['subcounty']?.toString();
    if (name == null ||
        quantity == null ||
        price == null ||
        district == null ||
        subcounty == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    await _ensureUser(phone);
    await GatewaySupabase.client.from('products').insert({
      'farmer_phone': phone,
      'category': categoryName,
      'category_id': categoryId,
      'name': name,
      'byproducts': context['byproducts'],
      'quantity_kg': quantity,
      'price_per_kg': price,
      'unit': unit,
      'ward': parish['name'],
      'subcounty': subcounty,
      'district': district,
      'status': 'available',
      'show_seller_number': context['show_seller_number'] == true,
    });
    await _saveSession(phone, 'MAIN_MENU', {});
    final byp = context['byproducts']?.toString();
    final bypText = (byp != null && byp.isNotEmpty)
        ? '\nByprod: ${_short(byp, 12)}'
        : '';
    return '✅ Listed ${_short(name, 15)}\n${_fmtQty(quantity)}$unit @ ${_fmtMoney(price)}$bypText';
  }

  // --- COOPERATIVES ---
  Future<String> _coopMenuInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    switch (input) {
      case '1':
        final user = await _user(phone, columns: 'district');
        final district = user?['district']?.toString();
        var query = GatewaySupabase.client
            .from('cooperatives')
            .select(
              'id,name,district,subcounty,parish,description,contact_phone',
            );
        if (district != null && district.isNotEmpty) {
          query = query.eq('district', district);
        }
        final rows = await query
            .order('created_at', ascending: false)
            .limit(20);
        final coops = rows.cast<Map<String, dynamic>>();
        if (coops.isEmpty) return '❌ No co-ops found.\n0. Back';
        context['coops'] = coops;
        context['coop_page'] = 1;
        await _saveSession(phone, 'COOP_LIST', context);
        return _buildCoopList(context);
      case '2':
        await _ensureUser(phone);
        await _saveSession(phone, 'COOP_REG_NAME', {});
        return 'Co-op name?';
      default:
        await _saveSession(phone, 'COOP_MENU', {});
        return 'Co-operatives:\n1. View Co-operatives\n2. Register a Co-op\n0. Back';
    }
  }

  String _buildCoopList(Map<String, dynamic> context) {
    final coops = ((context['coops'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final page = (context['coop_page'] as num?)?.toInt() ?? 1;
    final totalPages = coops.isEmpty ? 1 : ((coops.length - 1) ~/ 3) + 1;
    context['coop_total_pages'] = totalPages;
    final start = (page - 1) * 3;
    final end = (start + 3) > coops.length ? coops.length : (start + 3);
    final pageItems = coops.sublist(start, end);
    final lines = <String>['Co-ops $page/$totalPages:'];
    for (var i = 0; i < pageItems.length; i++) {
      lines.add(
        '${i + 1}. ${_short(pageItems[i]['name']?.toString() ?? 'Co-op', 18)}',
      );
    }
    if (page < totalPages) lines.add('99. Next');
    if (page > 1) lines.add('98. Prev');
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  Future<String> _coopListInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final page = (context['coop_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['coop_total_pages'] as num?)?.toInt() ?? 1;
    final coops = ((context['coops'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (input == '99' && page < totalPages) {
      context['coop_page'] = page + 1;
      await _saveSession(phone, 'COOP_LIST', context);
      return _buildCoopList(context);
    }
    if (input == '98' && page > 1) {
      context['coop_page'] = page - 1;
      await _saveSession(phone, 'COOP_LIST', context);
      return _buildCoopList(context);
    }
    final sel = int.tryParse(input);
    if (sel == null) return _buildCoopList(context);
    final idx = (page - 1) * 3 + (sel - 1);
    if (idx < 0 || idx >= coops.length || sel < 1 || sel > 3) {
      return _buildCoopList(context);
    }
    final coop = coops[idx];
    context['selected_coop'] = coop;
    await _saveSession(phone, 'COOP_DETAILS', context);
    return _coopDetailsText(coop);
  }

  String _coopDetailsText(Map<String, dynamic> coop) {
    final name = _short(coop['name']?.toString() ?? 'Co-op', 20);
    final parish = _short(coop['parish']?.toString() ?? '', 12);
    final district = _short(coop['district']?.toString() ?? '', 12);
    final desc = _short(coop['description']?.toString() ?? '', 30);
    final contact = coop['contact_phone']?.toString() ?? '';
    final loc = [parish, district].where((e) => e.isNotEmpty).join(',');
    final lines = <String>[name];
    if (loc.isNotEmpty) lines.add('Loc: $loc');
    if (desc.isNotEmpty) lines.add('About: $desc');
    if (contact.isNotEmpty) lines.add('Call: $contact');
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  Future<String> _coopDetailsInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final coop = context['selected_coop'] is Map
        ? Map<String, dynamic>.from(context['selected_coop'] as Map)
        : null;
    if (coop == null) {
      await _saveSession(phone, 'COOP_MENU', {});
      return 'Co-operatives:\n1. View Co-operatives\n2. Register a Co-op\n0. Back';
    }
    return _coopDetailsText(coop);
  }

  Future<String> _coopRegName(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final name = input.trim();
    if (name.isEmpty) return 'Co-op name?';
    context['coop_name'] = name;
    return _beginLocationFlow(
      phone,
      'COOP_REG_DISTRICT',
      context,
      prompt: 'Select district:',
    );
  }

  Future<String> _coopRegDistrict(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final district = _selectedOption(context, input);
    if (district == null) {
      return _numberedOptions('Select district:', _locationOptions(context));
    }
    context['district'] = district['name'];
    final subcounties = await _loadLocationOptions(
      'lango_subcounties',
      parentColumn: 'district_id',
      parentId: district['id'],
    );
    if (subcounties.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = subcounties;
    await _saveSession(phone, 'COOP_REG_SUBCOUNTY', context);
    return _numberedOptions('Select subcounty:', subcounties);
  }

  Future<String> _coopRegSubcounty(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final subcounty = _selectedOption(context, input);
    if (subcounty == null) {
      return _numberedOptions('Select subcounty:', _locationOptions(context));
    }
    context['subcounty'] = subcounty['name'];
    final parishes = await _loadLocationOptions(
      'lango_parishes',
      parentColumn: 'subcounty_id',
      parentId: subcounty['id'],
    );
    if (parishes.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = parishes;
    await _saveSession(phone, 'COOP_REG_PARISH', context);
    return _numberedOptions('Select parish:', parishes);
  }

  Future<String> _coopRegParish(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final parish = _selectedOption(context, input);
    if (parish == null) {
      return _numberedOptions('Select parish:', _locationOptions(context));
    }
    context['parish'] = parish['name'];
    await _saveSession(phone, 'COOP_REG_DESC', context);
    return 'Description?';
  }

  Future<String> _coopRegDesc(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    context['description'] = input.trim();
    await _saveSession(phone, 'COOP_REG_CONTACT', context);
    return 'Contact number?';
  }

  Future<String> _coopRegContact(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final contact = input.trim().isEmpty ? phone : input.trim();
    await GatewaySupabase.client.from('cooperatives').insert({
      'name': context['coop_name'],
      'district': context['district'],
      'subcounty': context['subcounty'],
      'parish': context['parish'],
      'description': context['description'],
      'contact_phone': contact,
      'created_by_phone': phone,
    });
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Co-op registered.';
  }

  // --- BULK DEMANDS ---
  Future<String> _bulkMenuInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    switch (input) {
      case '1':
        await _ensureUser(phone);
        await _saveSession(phone, 'BULK_POST_PRODUCT', {});
        return 'Product name?';
      case '2':
        final rows = await GatewaySupabase.client
            .from('bulk_demands')
            .select(
              'id,product_name,quantity,unit,target_price,district,buyer_phone',
            )
            .eq('status', 'active')
            .order('created_at', ascending: false)
            .limit(20);
        final demands = rows.cast<Map<String, dynamic>>();
        if (demands.isEmpty) return '❌ No active demands.\n0. Back';
        context['demands'] = demands;
        context['demand_page'] = 1;
        await _saveSession(phone, 'BULK_VIEW', context);
        return _buildDemandList(context);
      default:
        await _saveSession(phone, 'BULK_MENU', {});
        return 'Bulk Demands:\n1. Post a Demand\n2. View Demands\n0. Back';
    }
  }

  String _buildDemandList(Map<String, dynamic> context) {
    final demands = ((context['demands'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final page = (context['demand_page'] as num?)?.toInt() ?? 1;
    final totalPages = demands.isEmpty ? 1 : ((demands.length - 1) ~/ 3) + 1;
    context['demand_total_pages'] = totalPages;
    final start = (page - 1) * 3;
    final end = (start + 3) > demands.length ? demands.length : (start + 3);
    final pageItems = demands.sublist(start, end);
    final lines = <String>['Demands $page/$totalPages:'];
    for (var i = 0; i < pageItems.length; i++) {
      final d = pageItems[i];
      final name = _short(d['product_name']?.toString() ?? 'Item', 10);
      final qty = _fmtQty((d['quantity'] as num?)?.toDouble() ?? 0);
      final unit = _short(d['unit']?.toString() ?? 'KG', 3);
      final price = _fmtMoney((d['target_price'] as num?)?.toDouble() ?? 0);
      lines.add('${i + 1}. $qty$unit $name@$price');
    }
    if (page < totalPages) lines.add('99. Next');
    if (page > 1) lines.add('98. Prev');
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  Future<String> _bulkPostProduct(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final name = input.trim();
    if (name.isEmpty) return 'Product name?';
    context['demand_product'] = name;
    await _saveSession(phone, 'BULK_POST_QTY', context);
    return 'Quantity needed?';
  }

  Future<String> _bulkPostQty(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final qty = _parsePositiveNumber(input);
    if (qty == null) return getFriendlyError('ERR_NUMBER');
    context['demand_qty'] = qty;
    await _saveSession(phone, 'BULK_POST_UNIT', context);
    return 'Unit?\n(e.g. KG, Bag)';
  }

  Future<String> _bulkPostUnit(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final unit = input.trim();
    if (unit.isEmpty) return 'Unit?\n(e.g. KG, Bag)';
    context['demand_unit'] = unit;
    await _saveSession(phone, 'BULK_POST_PRICE', context);
    return 'Target price (UGX)?';
  }

  Future<String> _bulkPostPrice(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final price = _parsePositiveNumber(input);
    if (price == null) return getFriendlyError('ERR_NUMBER');
    final user = await _user(phone, columns: 'district');
    final district =
        context['demand_district']?.toString() ?? user?['district']?.toString();
    await GatewaySupabase.client.from('bulk_demands').insert({
      'buyer_phone': phone,
      'product_name': context['demand_product'],
      'quantity': context['demand_qty'],
      'unit': context['demand_unit'],
      'target_price': price,
      'district': district,
      'status': 'active',
    });
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Demand posted!';
  }

  Future<String> _bulkViewInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final page = (context['demand_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['demand_total_pages'] as num?)?.toInt() ?? 1;
    final demands = ((context['demands'] as List<dynamic>?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (input == '99' && page < totalPages) {
      context['demand_page'] = page + 1;
      await _saveSession(phone, 'BULK_VIEW', context);
      return _buildDemandList(context);
    }
    if (input == '98' && page > 1) {
      context['demand_page'] = page - 1;
      await _saveSession(phone, 'BULK_VIEW', context);
      return _buildDemandList(context);
    }
    final sel = int.tryParse(input);
    if (sel == null) return _buildDemandList(context);
    final idx = (page - 1) * 3 + (sel - 1);
    if (idx < 0 || idx >= demands.length || sel < 1 || sel > 3) {
      return _buildDemandList(context);
    }
    final d = demands[idx];
    context['selected_demand'] = d;
    await _saveSession(phone, 'BULK_DETAILS', context);
    return _demandDetailsText(d);
  }

  Future<String> _bulkDetailsInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final d = context['selected_demand'] is Map
        ? Map<String, dynamic>.from(context['selected_demand'] as Map)
        : (context['matching_demand'] is Map
              ? Map<String, dynamic>.from(context['matching_demand'] as Map)
              : null);
    if (d == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    return _demandDetailsText(d);
  }

  // --- MY ACCOUNT ---
  String _myAccountMenu() =>
      'My Account:\n1. My Listings\n2. Delete Account\n3. Reset PIN\n0. Back';

  Future<String> _myAccountInput(String phone, String input) async {
    switch (input) {
      case '1':
        return _startMyListings(phone);
      case '2':
        final user = await _user(phone, columns: 'phone');
        if (user == null) {
          await _saveSession(phone, 'MAIN_MENU', {});
          return mainMenu;
        }
        await _saveSession(phone, 'AWAITING_DELETE_PIN', {});
        return '⚠️ This removes all your listings.\nEnter 4-digit PIN to confirm:';
      case '3':
        await _saveSession(phone, 'AWAITING_RESET_PINS', {});
        return 'Reply with current PIN, new PIN (e.g. 1234,5678):';
      default:
        return _myAccountMenu();
    }
  }

  Future<String> _startMyListings(String phone) async {
    final rows = await GatewaySupabase.client
        .from('products')
        .select('id')
        .eq('farmer_phone', phone)
        .order('created_at', ascending: false);
    final ids = rows
        .cast<Map<String, dynamic>>()
        .map((row) => row['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();
    if (ids.isEmpty) {
      await _saveSession(phone, 'MY_ACCOUNT', {});
      return '❌ No listings found.\n0. Back';
    }
    final totalPages = ids.length <= 3 ? 1 : ((ids.length - 1) ~/ 3) + 1;
    final context = <String, dynamic>{
      'my_listings': ids,
      'current_page': 1,
      'total_pages': totalPages,
    };
    await _saveSession(phone, 'MY_LISTINGS', context);
    return _buildMyListingsMenu(context);
  }

  Future<String> _buildMyListingsMenu(Map<String, dynamic> context) async {
    final currentPage = (context['current_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['total_pages'] as num?)?.toInt() ?? 1;
    final ids = ((context['my_listings'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();
    if (ids.isEmpty) return '❌ No active listings.\n0. Back';
    final start = (currentPage - 1) * 3;
    final end = (start + 3) > ids.length ? ids.length : (start + 3);
    final pageIds = ids.sublist(start, end);
    final rows = await GatewaySupabase.client
        .from('products')
        .select('id,name,quantity_kg,unit')
        .inFilter('id', pageIds);
    final byId = {
      for (final row in rows.cast<Map<String, dynamic>>())
        row['id'].toString(): row,
    };
    final lines = <String>['Listings $currentPage/$totalPages:'];
    for (var i = 0; i < pageIds.length; i++) {
      final item = byId[pageIds[i]];
      if (item == null) continue;
      final name = _short(item['name']?.toString() ?? 'Item', 15);
      final qty = _fmtQty((item['quantity_kg'] as num?)?.toDouble() ?? 0);
      final unit = _short(item['unit']?.toString() ?? 'KG', 4);
      lines.add('${i + 1}. $name $qty$unit');
    }
    if (currentPage < totalPages) lines.add('99. Next');
    if (currentPage > 1) lines.add('98. Prev');
    lines.add('Reply no. to DELETE');
    lines.add('0. Back');
    return SmsFormatter.enforceLimit(lines.join('\n'));
  }

  Future<String> _myListingsInput(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final currentPage = (context['current_page'] as num?)?.toInt() ?? 1;
    final totalPages = (context['total_pages'] as num?)?.toInt() ?? 1;
    final ids = ((context['my_listings'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();
    if (input == '99' && currentPage < totalPages) {
      context['current_page'] = currentPage + 1;
      await _saveSession(phone, 'MY_LISTINGS', context);
      return _buildMyListingsMenu(context);
    }
    if (input == '98' && currentPage > 1) {
      context['current_page'] = currentPage - 1;
      await _saveSession(phone, 'MY_LISTINGS', context);
      return _buildMyListingsMenu(context);
    }
    final selection = int.tryParse(input);
    if (selection == null) return _buildMyListingsMenu(context);
    final start = (currentPage - 1) * 3;
    final pageCount = ids.isEmpty
        ? 0
        : ((start + 3) > ids.length ? ids.length - start : 3);
    if (selection < 1 || selection > pageCount) {
      return _buildMyListingsMenu(context);
    }
    final productId = ids[start + (selection - 1)];
    final row = await GatewaySupabase.client
        .from('products')
        .select('id,name')
        .eq('id', productId)
        .eq('farmer_phone', phone)
        .maybeSingle();
    if (row == null) return _startMyListings(phone);
    final name = row['name']?.toString() ?? 'item';
    final nextContext = <String, dynamic>{
      'delete_product_id': productId,
      'delete_product_name': name,
    };
    await _saveSession(phone, 'CONFIRM_DELETE_PRODUCT', nextContext);
    return '⚠️ Delete ${_short(name, 15)}?\n1. Yes\n2. No';
  }

  Future<String> _confirmDeleteProduct(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    if (input == '2') return _startMyListings(phone);
    if (input != '1') {
      final name = context['delete_product_name']?.toString() ?? 'item';
      return '⚠️ Delete ${_short(name, 15)}?\n1. Yes\n2. No';
    }
    final productId = context['delete_product_id']?.toString();
    if (productId == null || productId.isEmpty) return _startMyListings(phone);
    await _saveSession(phone, 'AWAITING_DELETE_PRODUCT_PIN', context);
    return 'Enter your 4-digit PIN to delete this listing:';
  }

  Future<String> _deleteProductWithPin(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    if (!_isPin(input)) return getFriendlyError('ERR_PIN');
    final verified = await _verifyItemPin(phone, input);
    if (verified != true) return getFriendlyError('ERR_PIN');
    final productId = context['delete_product_id']?.toString();
    if (productId == null || await _ownedItem(phone, productId) == null) {
      await _saveSession(phone, 'MY_ACCOUNT', {});
      return '❌ Item not found in your listings.';
    }
    await _deleteOwnedItem(phone, productId);
    await _saveSession(phone, 'MY_ACCOUNT', {});
    return '✅ Deleted.\n1. My Listings\n2. Delete Account\n0. Back';
  }

  Future<String> _confirmDeleteAccount(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    if (!_isPin(input)) return getFriendlyError('ERR_PIN');
    final verified = await GatewaySupabase.client.rpc(
      'verify_market_pin',
      params: {'p_phone': phone, 'p_pin': input},
    );
    if (verified != true) return getFriendlyError('ERR_PIN');

    final productRows = await GatewaySupabase.client
        .from('products')
        .select('id')
        .eq('farmer_phone', phone);
    final productIds = productRows
        .cast<Map<String, dynamic>>()
        .map((row) => row['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();

    await GatewaySupabase.client
        .from('orders')
        .delete()
        .eq('buyer_phone', phone);
    await GatewaySupabase.client
        .from('orders')
        .delete()
        .eq('seller_phone', phone);
    if (productIds.isNotEmpty) {
      await GatewaySupabase.client
          .from('orders')
          .delete()
          .inFilter('product_id', productIds);
    }
    await GatewaySupabase.client
        .from('products')
        .delete()
        .eq('farmer_phone', phone);
    await GatewaySupabase.client.from('sessions').delete().eq('phone', phone);
    await GatewaySupabase.client.from('users').delete().eq('phone', phone);
    return '✅ Account deleted.';
  }

  Future<String> _completePinReset(String phone, String input) async {
    final pins = _pipeFields(input);
    if (pins.length != 2 || !_isPin(pins[0]) || !_isPin(pins[1])) {
      return '❌ Reply with current PIN, new PIN (e.g. 1234,5678):';
    }
    return _resetAccountPin(phone, pins[0], pins[1]);
  }

  Future<String> _resetAccountPin(
    String phone,
    String oldPin,
    String newPin,
  ) async {
    if (!_isPin(oldPin) || !_isPin(newPin)) {
      return '❌ Use: BFL ACCOUNT PIN RESET 1234,5678';
    }
    if (oldPin == newPin) {
      await _saveSession(phone, 'MY_ACCOUNT', {});
      return '❌ New PIN must be different from the current PIN.';
    }
    final verified = await GatewaySupabase.client.rpc(
      'verify_market_pin',
      params: {'p_phone': phone, 'p_pin': oldPin},
    );
    if (verified != true) return getFriendlyError('ERR_PIN');
    await GatewaySupabase.client.rpc(
      'reset_market_pin',
      params: {'p_phone': phone, 'p_old_pin': oldPin, 'p_new_pin': newPin},
    );
    await _saveSession(phone, 'MY_ACCOUNT', {});
    return '✅ PIN reset successfully.';
  }

  // --- Registration/auth helpers ---
  Future<String> _authenticate(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    if (!_isPin(input)) return '❌ Enter 4-digit PIN:';
    final verified = await GatewaySupabase.client.rpc(
      'verify_market_pin',
      params: {'p_phone': phone, 'p_pin': input},
    );
    if (verified == null) {
      await _saveSession(phone, 'PIN_SETUP', context);
      return 'Create 4-digit PIN:';
    }
    if (verified != true) return getFriendlyError('ERR_PIN');
    final pendingPowerCommand = context['pending_power_command'] as String?;
    await _saveSession(phone, 'MAIN_MENU', {});
    if (pendingPowerCommand != null) {
      final match = _powerCommandPattern.firstMatch(pendingPowerCommand);
      if (match != null) return _insertPowerListing(phone, match);
    }
    return mainMenu;
  }

  Future<String> _setInitialPin(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    if (!_isPin(input)) return '❌ PIN must be 4 digits:';
    await GatewaySupabase.client.rpc(
      'set_market_pin',
      params: {'p_phone': phone, 'p_pin': input},
    );
    final pendingPowerCommand = context['pending_power_command'] as String?;
    await _saveSession(phone, 'MAIN_MENU', {});
    if (pendingPowerCommand != null) {
      final match = _powerCommandPattern.firstMatch(pendingPowerCommand);
      if (match != null) return _insertPowerListing(phone, match);
    }
    return mainMenu;
  }

  Future<String> _accountMenuInput(String phone, String input) async {
    if (input != '1') return 'My Account\n1. Register\n0. Back';
    await _saveSession(phone, 'REG_NAME', {});
    return 'Your full name?';
  }

  Future<String> _registrationName(String phone, String input) async {
    final name = input.trim();
    if (name.isEmpty) return 'Your full name?';
    await _saveSession(phone, 'REG_PIN', {'name': name});
    return 'Create 4-digit PIN:';
  }

  Future<String> _registrationPin(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    if (!_isPin(input)) return '❌ PIN must be 4 digits:';
    final name = context['name'] as String?;
    if (name == null || name.trim().isEmpty) {
      await _saveSession(phone, 'REG_NAME', {});
      return 'Your full name?';
    }
    final pinHash = await GatewaySupabase.client.rpc(
      'hash_market_pin',
      params: {'p_pin': input},
    );
    if (pinHash is! String || !pinHash.startsWith(r'$2')) {
      return getFriendlyError('ERR_GENERIC');
    }
    return _beginLocationFlow(phone, 'REG_DISTRICT', {
      'name': name.trim(),
      'pin_hash': pinHash,
    }, prompt: 'Select district:');
  }

  Future<String> _registrationDistrict(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final district = _selectedOption(context, input);
    if (district == null) {
      return _numberedOptions('Select district:', _locationOptions(context));
    }
    context['district'] = district['name'];
    final subcounties = await _loadLocationOptions(
      'lango_subcounties',
      parentColumn: 'district_id',
      parentId: district['id'],
    );
    if (subcounties.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = subcounties;
    await _saveSession(phone, 'REG_SUBCOUNTY', context);
    return _numberedOptions('Select subcounty:', subcounties);
  }

  Future<String> _registrationSubcounty(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final subcounty = _selectedOption(context, input);
    if (subcounty == null) {
      return _numberedOptions('Select subcounty:', _locationOptions(context));
    }
    context['subcounty'] = subcounty['name'];
    final parishes = await _loadLocationOptions(
      'lango_parishes',
      parentColumn: 'subcounty_id',
      parentId: subcounty['id'],
    );
    if (parishes.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = parishes;
    await _saveSession(phone, 'REG_PARISH', context);
    return _numberedOptions('Select parish:', parishes);
  }

  Future<String> _registrationParish(
    String phone,
    String input,
    Map<String, dynamic> context,
  ) async {
    final parish = _selectedOption(context, input);
    if (parish == null) {
      return _numberedOptions('Select parish:', _locationOptions(context));
    }
    final name = context['name'] as String?;
    final pinHash = context['pin_hash'] as String?;
    final district = context['district'] as String?;
    final subcounty = context['subcounty'] as String?;
    if (name == null ||
        pinHash == null ||
        district == null ||
        subcounty == null) {
      await _saveSession(phone, 'MAIN_MENU', {});
      return mainMenu;
    }
    await GatewaySupabase.client.rpc(
      'register_lango_user',
      params: {
        'p_phone': phone,
        'p_name': name,
        'p_pin_hash': pinHash,
        'p_district': district,
        'p_subcounty': subcounty,
        'p_ward': parish['name'],
      },
    );
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Registered successfully.';
  }

  Future<String> _registerFromShortcut(
    String phone,
    RegExpMatch command,
  ) async {
    final name = command.group(1)?.trim();
    final pin = command.group(2);
    if (name == null || name.isEmpty || pin == null || !_isPin(pin)) {
      return '❌ Use: BFL REGISTER FULL NAME 1234';
    }

    final existingUser = await _user(phone, columns: 'phone');
    if (existingUser != null) {
      return '❌ This phone is already registered.';
    }

    final pinHash = await GatewaySupabase.client.rpc(
      'hash_market_pin',
      params: {'p_pin': pin},
    );
    if (pinHash is! String || !pinHash.startsWith(r'$2')) {
      return getFriendlyError('ERR_GENERIC');
    }
    await GatewaySupabase.client.rpc(
      'register_lango_user',
      params: {
        'p_phone': phone,
        'p_name': name,
        'p_pin_hash': pinHash,
        'p_district': null,
        'p_subcounty': null,
        'p_ward': null,
      },
    );
    return '✅ Registered successfully.';
  }

  Future<String> _beginLocationFlow(
    String phone,
    String menu,
    Map<String, dynamic> context, {
    required String prompt,
  }) async {
    final districts = await _loadLocationOptions('lango_districts');
    if (districts.isEmpty) return getFriendlyError('ERR_LOCATION');
    context['location_options'] = districts;
    await _saveSession(phone, menu, context);
    return _numberedOptions(prompt, districts);
  }

  // --- Seller reply handling ---
  Future<String?> handleSellerReply(String sellerPhone, String message) async {
    if (await isAccountBlocked(sellerPhone)) {
      return '⛔ This account is blocked. Contact BUY FROM LANGO support.';
    }
    final input = message.trim();
    final lower = input.toLowerCase();
    if (input != '1' && !lower.startsWith('reply 1')) return null;

    final contactRows = await GatewaySupabase.client
        .from('orders')
        .select('id,buyer_phone,product_id,seller_phone,request_type,status')
        .eq('seller_phone', sellerPhone)
        .eq('request_type', 'request_contact')
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(1);
    final contact = contactRows.isEmpty
        ? null
        : Map<String, dynamic>.from(contactRows.first);
    if (contact != null) {
      await GatewaySupabase.client
          .from('orders')
          .update({'status': 'approved'})
          .eq('id', contact['id']);
      final buyerPhone = contact['buyer_phone']?.toString() ?? '';
      if (buyerPhone.isNotEmpty) {
        await _notify(buyerPhone, '✅ Contact approved.\nSeller: $sellerPhone');
      }
      return '✅ Contact shared.';
    }

    final negotiateRows = await GatewaySupabase.client
        .from('orders')
        .select('id,buyer_phone,product_id,seller_phone,request_type,status')
        .eq('seller_phone', sellerPhone)
        .eq('request_type', 'negotiate')
        .eq('status', 'negotiating')
        .order('created_at', ascending: false)
        .limit(1);
    final negotiation = negotiateRows.isEmpty
        ? null
        : Map<String, dynamic>.from(negotiateRows.first);
    if (negotiation == null) return null;

    await GatewaySupabase.client
        .from('orders')
        .update({'status': 'accepted'})
        .eq('id', negotiation['id']);
    final productId = negotiation['product_id']?.toString();
    if (productId != null && productId.isNotEmpty) {
      await GatewaySupabase.client
          .from('products')
          .update({'status': 'sold'})
          .eq('id', productId);
    }
    final buyerPhone = negotiation['buyer_phone']?.toString() ?? '';
    final productName = await _productName(productId);
    if (buyerPhone.isNotEmpty) {
      await _notify(
        buyerPhone,
        '✅ Offer accepted.\n${_short(productName, 15)}\nSeller:$sellerPhone',
      );
    }
    return '✅ Offer accepted.';
  }

  Future<String> _productName(String? productId) async {
    if (productId == null || productId.isEmpty) return 'item';
    final row = await GatewaySupabase.client
        .from('products')
        .select('name')
        .eq('id', productId)
        .maybeSingle();
    return row?['name']?.toString() ?? 'item';
  }

  Future<String> _handlePowerCommand(
    String phone,
    String raw,
    RegExpMatch match,
  ) async {
    final pin = match.group(6);
    if (pin == null || !_isPin(pin)) return '❌ Enter a 4-digit PIN.';
    final verified = await _verifyItemPin(phone, pin);
    if (verified != true) return getFriendlyError('ERR_PIN');
    return _insertPowerListing(phone, match);
  }

  Future<String> _insertPowerListing(String phone, RegExpMatch match) async {
    final name = match.group(1)?.trim();
    final quantity = _parsePositiveNumber(match.group(2) ?? '');
    final unit = match.group(3)?.trim().toUpperCase();
    final price = _parsePositiveNumber(match.group(4) ?? '');
    final locationInput = match.group(5)?.trim();
    if (name == null ||
        name.isEmpty ||
        quantity == null ||
        unit == null ||
        price == null ||
        locationInput == null ||
        locationInput.isEmpty) {
      return '❌ Use: BFL ADD NAME QTY UNIT PRICE LOCATION';
    }
    final resolved = await GatewaySupabase.client.rpc(
      'resolve_lango_location',
      params: {'input_text': locationInput},
    );
    final location = _resolvedLocation(resolved);
    if (location == null) return getFriendlyError('ERR_LOCATION');
    await _ensureUser(phone);
    await GatewaySupabase.client.from('products').insert({
      'farmer_phone': phone,
      'source': 'sms',
      'category': _categoryForUnit(unit),
      'name': name,
      'byproducts': null,
      'quantity_kg': quantity,
      'price_per_kg': price,
      'unit': unit,
      'ward': location['ward'],
      'subcounty': location['subcounty'],
      'district': location['district'],
      'status': 'available',
      'show_seller_number': true,
    });
    await _saveSession(phone, 'MAIN_MENU', {});
    return '✅ Listed ${_short(name, 15)}\n${_fmtQty(quantity)}$unit @ ${_fmtMoney(price)}';
  }

  // --- Utilities ---
  Future<void> _notify(String to, String message) async {
    final sender = _sendSms;
    if (sender == null) return;
    try {
      await sender(to, SmsFormatter.enforceLimit(message));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _loadLocationOptions(
    String table, {
    String? parentColumn,
    Object? parentId,
  }) async {
    var query = GatewaySupabase.client.from(table).select('id,name');
    if (parentColumn != null) {
      final id = parentId;
      if (id == null) {
        throw ArgumentError.value(parentId, 'parentId', 'Must not be null');
      }
      query = query.eq(parentColumn, id);
    }
    final rows = await query.order('name');
    return rows.cast<Map<String, dynamic>>();
  }

  List<Map<String, dynamic>> _locationOptions(Map<String, dynamic> context) {
    final options = context['location_options'];
    if (options is! List) return [];
    return options
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Map<String, dynamic>? _selectedOption(
    Map<String, dynamic> context,
    String input,
  ) {
    final index = int.tryParse(input);
    final options = _locationOptions(context);
    if (index == null || index < 1 || index > options.length) return null;
    return options[index - 1];
  }

  Map<String, dynamic>? _findLocationByName(
    List<Map<String, dynamic>> options,
    String name,
  ) {
    final normalized = name.trim().toLowerCase();
    for (final option in options) {
      if (option['name']?.toString().trim().toLowerCase() == normalized) {
        return option;
      }
    }
    return null;
  }

  String _numberedOptions(String prompt, List<Map<String, dynamic>> options) {
    final limited = options.take(9).toList();
    final choices = limited.indexed
        .map(
          (entry) =>
              '${entry.$1 + 1}. ${_short(entry.$2['name']?.toString() ?? '', 15)}',
        )
        .join('\n');
    final text = choices.isEmpty ? prompt : '$prompt\n$choices\n0. Back';
    return SmsFormatter.enforceLimit(text);
  }

  Map<String, dynamic>? _resolvedLocation(dynamic result) {
    dynamic row = result;
    if (row is List) {
      if (row.isEmpty) return null;
      row = row.first;
    }
    if (row is! Map) return null;
    final district = _locationField(row, ['district', 'district_name']);
    final subcounty = _locationField(row, ['subcounty', 'subcounty_name']);
    final parish = _locationField(row, ['parish', 'parish_name', 'ward']);
    if (district == null || subcounty == null || parish == null) return null;
    return {'district': district, 'subcounty': subcounty, 'ward': parish};
  }

  String? _locationField(Map row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return null;
  }

  String _categoryForUnit(String unit) {
    final normalized = unit.toLowerCase();
    if (const {
      'head',
      'heads',
      'bird',
      'birds',
      'animal',
      'animals',
    }.contains(normalized)) {
      return 'Livestock';
    }
    if (const {'service', 'services', 'trip', 'trips'}.contains(normalized)) {
      return 'Services';
    }
    return 'Crops';
  }

  Future<void> _saveSession(
    String phone,
    String menu,
    Map<String, dynamic> context,
  ) async {
    await GatewaySupabase.client.from('sessions').upsert({
      'phone': phone,
      'current_menu': menu,
      'context_data': context,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'phone');
  }

  Map<String, dynamic> _context(dynamic value) {
    if (value is Map<String, dynamic>) return Map.of(value);
    if (value is Map) return Map<String, dynamic>.from(value);
    return {};
  }

  bool _isPin(String input) => RegExp(r'^\d{4}$').hasMatch(input);

  double? _parsePositiveNumber(String input) {
    final normalized = input.replaceAll(',', '').trim();
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(normalized)) return null;
    final value = double.tryParse(normalized);
    return value != null && value > 0 ? value : null;
  }

  String _fmtQty(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();

  String _fmtMoney(double value) {
    final raw = value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
    final parts = raw.split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length == 1 ? whole : '$whole.${parts.last}';
  }

  String _short(String value, int max) {
    if (value.length <= max) return value;
    if (max <= 3) return value.substring(0, max);
    return '${value.substring(0, max - 3)}...';
  }
}
