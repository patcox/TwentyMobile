import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pocketcrm/core/data/country_codes.dart';
import 'package:pocketcrm/core/utils/phone_format.dart';

class PhoneInputField extends StatefulWidget {
  final String? initialValue;
  final ValueChanged<String?> onChanged;
  final FormFieldValidator<String>? validator;

  const PhoneInputField({
    super.key,
    this.initialValue,
    required this.onChanged,
    this.validator,
  });

  /// Splits [phone] into a calling code and the rest. Numbers without a calling
  /// code get the one of the phone's region.
  static (String, String) parseE164(String? phone) {
    final fallback = defaultCountry().dialCode;
    var p = phone?.trim() ?? '';
    if (p.startsWith('00')) {
      p = '+${p.substring(2)}';
    }
    String clean(String text) =>
        text.replaceAll(RegExp(r'[^0-9\s\-]'), '').trim();
    if (!p.startsWith('+')) return (fallback, clean(p));

    for (var i = 4; i >= 2; i--) {
      if (p.length > i) {
        final prefix = p.substring(0, i);
        if (countryCodes.any((c) => c.dialCode == prefix)) {
          return (prefix, clean(p.substring(i)));
        }
      }
    }
    return (fallback, clean(p));
  }

  @override
  State<PhoneInputField> createState() => _PhoneInputFieldState();
}

class _PhoneInputFieldState extends State<PhoneInputField> {
  late CountryCode _selectedCountry;
  late final TextEditingController _controller;
  String? _lastSent;

  bool get _isUsStyle => _selectedCountry.dialCode == '+1';

  @override
  void initState() {
    super.initState();
    final (country, text) = _read(widget.initialValue);
    _selectedCountry = country;
    _controller = TextEditingController(text: text);
    _controller.addListener(_updateValue);
  }

  @override
  void didUpdateWidget(PhoneInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.initialValue ?? '';
    // What was typed here comes back from the form; only a new number counts.
    if (value == (oldWidget.initialValue ?? '') || value == (_lastSent ?? '')) {
      return;
    }
    final (country, text) = _read(value);
    if (value.isNotEmpty) _selectedCountry = country;
    _controller.text = text;
  }

  (CountryCode, String) _read(String? value) {
    final (dialCode, localNumber) = PhoneInputField.parseE164(value);
    final preferred = defaultCountry();
    final country = preferred.dialCode == dialCode
        ? preferred
        : countryCodes.firstWhere((c) => c.dialCode == dialCode);
    return (
      country,
      dialCode == '+1' ? UsPhoneFormatter.format(localNumber) : localNumber,
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_updateValue);
    _controller.dispose();
    super.dispose();
  }

  void _updateValue() {
    final digits = _controller.text.replaceAll(RegExp(r'\D'), '');
    _lastSent = digits.isEmpty ? null : '${_selectedCountry.dialCode}$digits';
    widget.onChanged(_lastSent);
  }

  InputDecoration _decoration(BorderRadius corners) => InputDecoration(
    border: OutlineInputBorder(borderRadius: corners),
    enabledBorder: OutlineInputBorder(
      borderRadius: corners,
      borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
    ),
  );

  void _showCountryPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => _CountryPickerSheet(
        onSelected: (country) {
          final wasUsStyle = _isUsStyle;
          setState(() => _selectedCountry = country);
          if (_isUsStyle) {
            _controller.text = UsPhoneFormatter.format(_controller.text);
          } else if (wasUsStyle) {
            _controller.text = _controller.text.replaceAll(RegExp(r'\D'), '');
          }
          _updateValue();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.bodyLarge;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Drawn as a text field, so both boxes always have the same height.
        SizedBox(
          width: 110,
          child: InkWell(
            onTap: _showCountryPicker,
            child: InputDecorator(
              decoration: _decoration(
                const BorderRadius.horizontal(left: Radius.circular(8)),
              ).copyWith(
                contentPadding: const EdgeInsets.fromLTRB(10, 13, 6, 13),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selectedCountry.flag} ${_selectedCountry.dialCode}',
                      style: textStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down,
                    size: 20,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextFormField(
            controller: _controller,
            style: textStyle,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              if (_isUsStyle)
                const UsPhoneFormatter()
              else
                FilteringTextInputFormatter.allow(RegExp(r'[0-9\s\-]')),
            ],
            decoration: _decoration(
              const BorderRadius.horizontal(right: Radius.circular(8)),
            ).copyWith(
              hintText: switch (_selectedCountry.dialCode) {
                '+1' => '(650) 555-0100',
                '+39' => '333 123 4567',
                _ => null,
              },
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return null;
              final cleanValue = value.replaceAll(RegExp(r'\D'), '');
              final fullNumber = '${_selectedCountry.dialCode}$cleanValue';

              if (!fullNumber.startsWith('+')) {
                 return 'Invalid number';
              }
              if (cleanValue.length < 8) {
                return 'Invalid number — enter at least 8 digits';
              }
              if (fullNumber.length > 15) {
                return 'Invalid number — enter at most 15 digits';
              }
              if (widget.validator != null) {
                 return widget.validator!(value);
              }
              return null;
            },
          ),
        ),
      ],
    );
  }
}

class _CountryPickerSheet extends StatefulWidget {
  final ValueChanged<CountryCode> onSelected;

  const _CountryPickerSheet({required this.onSelected});

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<CountryCode> _filteredCountries = countryCodes;

  @override
  void initState() {
    super.initState();
    // Sort all countries alphabetically
    final sorted = List<CountryCode>.from(countryCodes)
      ..sort((a, b) => a.name.compareTo(b.name));
    _filteredCountries = sorted;

    _searchController.addListener(() {
      final query = _searchController.text.toLowerCase();
      setState(() {
        _filteredCountries = sorted.where((c) {
          return c.name.toLowerCase().contains(query) ||
                 c.dialCode.contains(query);
        }).toList();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search country or prefix',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _filteredCountries.length,
                itemBuilder: (context, index) {
                  final c = _filteredCountries[index];
                  return ListTile(
                    leading: Text(c.flag, style: const TextStyle(fontSize: 24)),
                    title: Text(c.name),
                    trailing: Text(c.dialCode),
                    onTap: () {
                      widget.onSelected(c);
                      Navigator.of(context).pop();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
