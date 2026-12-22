import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class DeliveryLocationBar extends StatefulWidget {
  final bool compact;
  const DeliveryLocationBar({super.key, this.compact = false});

  @override
  State<DeliveryLocationBar> createState() => _DeliveryLocationBarState();
}

class _DeliveryLocationBarState extends State<DeliveryLocationBar> {
  static const String _storageKey = 'mm_user_delivery_location';

  String? _locationLabel;

  @override
  void initState() {
    super.initState();
    _loadOrDetectLocation();
  }

  Future<String?> _detectCityAndPin() async {
    final endpoints = [
      'https://ipwho.is/',
      'https://ipapi.co/json/',
      'http://ip-api.com/json/',
    ];
    for (final url in endpoints) {
      try {
        final res = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) continue;
        final data = jsonDecode(res.body);
        if (data is! Map<String, dynamic>) continue;
        final city = (data['city'] ?? '').toString().trim();
        final pin = (data['postal'] ?? data['zip'] ?? '').toString().trim();
        final label = [city, pin].where((s) => s.isNotEmpty).join(', ');
        if (label.isNotEmpty) return label;
      } catch (_) {}
    }
    return null;
  }

  Future<void> _loadOrDetectLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);
      if (saved != null && saved.isNotEmpty) {
        if (mounted) setState(() => _locationLabel = saved);
        return;
      }

      // Prompt for device location permission on first launch (like Nykaa)
      String? label;
      try {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (serviceEnabled) {
          var perm = await Geolocator.checkPermission();
          if (perm == LocationPermission.denied) {
            perm = await Geolocator.requestPermission();
          }
          if (perm == LocationPermission.whileInUse ||
              perm == LocationPermission.always) {
            final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.medium,
                timeLimit: Duration(seconds: 8),
              ),
            );
            final res = await http
                .get(
                  Uri.parse(
                    'https://nominatim.openstreetmap.org/reverse?format=json&lat=${pos.latitude}&lon=${pos.longitude}',
                  ),
                  headers: {'User-Agent': 'MakeupMysteryApp/1.0'},
                )
                .timeout(const Duration(seconds: 8));
            if (res.statusCode == 200) {
              final data = jsonDecode(res.body);
              final addr = (data['address'] as Map?) ?? {};
              final city = (addr['city'] ??
                      addr['town'] ??
                      addr['village'] ??
                      addr['state_district'] ??
                      '')
                  .toString()
                  .trim();
              final pin = (addr['postcode'] ?? '').toString().trim();
              final gpsLabel =
                  [city, pin].where((s) => s.isNotEmpty).join(', ');
              if (gpsLabel.isNotEmpty) label = gpsLabel;
            }
          }
        }
      } catch (_) {}

      // Fallback to IP geolocation if GPS permission denied or unavailable
      label ??= await _detectCityAndPin();
      if (label != null && label.isNotEmpty) {
        await prefs.setString(_storageKey, label);
        if (mounted) setState(() => _locationLabel = label);
      }
    } catch (_) {
      // Ignore silent network errors
    }
  }

  Future<void> _saveLocation(String label) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, label);
    if (mounted) {
      setState(() => _locationLabel = label);
    }
  }

  void _openLocationSheet() {
    final controller = TextEditingController();
    String? errorMsg;
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> applyPincode() async {
              final pin = controller.text.trim();
              if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
                setSheetState(
                  () => errorMsg = 'Please enter a valid 6-digit pincode.',
                );
                return;
              }
              setSheetState(() {
                isLoading = true;
                errorMsg = null;
              });
              try {
                final res = await http
                    .get(Uri.parse('https://api.postalpincode.in/pincode/$pin'))
                    .timeout(const Duration(seconds: 8));
                if (res.statusCode == 200) {
                  final decoded = jsonDecode(res.body);
                  if (decoded is List &&
                      decoded.isNotEmpty &&
                      decoded[0]['PostOffice'] is List &&
                      (decoded[0]['PostOffice'] as List).isNotEmpty) {
                    final office = decoded[0]['PostOffice'][0];
                    final city = (office['District'] ?? office['Name'] ?? '')
                        .toString()
                        .trim();
                    final label =
                        [city, pin].where((s) => s.isNotEmpty).join(', ');
                    await _saveLocation(label);
                    if (ctx.mounted) Navigator.pop(ctx);
                    return;
                  }
                }
                setSheetState(() {
                  isLoading = false;
                  errorMsg = 'Pincode not found. Please check and try again.';
                });
              } catch (_) {
                await _saveLocation(pin);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            }

            Future<void> autoDetect() async {
              setSheetState(() {
                isLoading = true;
                errorMsg = null;
              });
              final label = await _detectCityAndPin();
              if (label != null && label.isNotEmpty) {
                await _saveLocation(label);
                if (ctx.mounted) Navigator.pop(ctx);
                return;
              }
              setSheetState(() {
                isLoading = false;
                errorMsg =
                    'Could not detect location. Please enter pincode.';
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Choose your location',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Enter your pincode or auto-detect your location for delivery.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF6B7280)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: isLoading ? null : autoDetect,
                      icon: const Icon(
                        Icons.my_location,
                        size: 16,
                        color: Color(0xFF7A0E2E),
                      ),
                      label: const Text(
                        'Use my current location',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF7A0E2E),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFF5F9),
                        side: const BorderSide(
                          color: Color(0xFF7A0E2E),
                          width: 1.2,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: const [
                      Expanded(child: Divider(color: Color(0xFFE5E7EB))),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'OR',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: Color(0xFFE5E7EB))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'Enter 6-digit pincode',
                            hintStyle: const TextStyle(fontSize: 13),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(0xFFD1D5DB),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: isLoading ? null : applyPincode,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF111827),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Apply',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ],
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFE11D48),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = _locationLabel != null
        ? 'Deliver to $_locationLabel'
        : 'Select location';

    if (widget.compact) {
      return GestureDetector(
        onTap: _openLocationSheet,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF5F9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFFCE7F3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.location_on,
                size: 13,
                color: Color(0xFF7A0E2E),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 14,
                color: Color(0xFF6B7280),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: _openLocationSheet,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        color: Colors.transparent,
        child: Row(
          children: [
            SvgPicture.string(
              '<svg viewBox="0 0 24 24" fill="#E91E79"><path d="M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7zm0 9.5a2.5 2.5 0 110-5 2.5 2.5 0 010 5z"/></svg>',
              width: 15,
              height: 15,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF111827),
                ),
              ),
            ),
            const SizedBox(width: 4),
            SvgPicture.string(
              '<svg viewBox="0 0 20 20" fill="#6B7280"><path fill-rule="evenodd" d="M5.23 7.21a.75.75 0 011.06.02L10 11.168l3.71-3.938a.75.75 0 111.08 1.04l-4.25 4.5a.75.75 0 01-1.08 0l-4.25-4.5a.75.75 0 01.02-1.06z" clip-rule="evenodd"/></svg>',
              width: 14,
              height: 14,
            ),
          ],
        ),
      ),
    );
  }
}
