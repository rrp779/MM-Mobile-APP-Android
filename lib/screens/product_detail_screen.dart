import '../widgets/winter_snow_overlay.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:provider/provider.dart';
import '../providers/wishlist_provider.dart';
import '../models/product.dart';
import '../models/product_variant.dart';
import '../graphql/product_detail_query.dart';
import '../widgets/product_card.dart';
import '../widgets/inner_page_app_bar.dart';
import '../widgets/product_bottom_bar.dart';
import '../widgets/product_horizontal_slider.dart';
import '../widgets/product_detail_skeleton.dart';
import '../services/review_service.dart';
import 'package:cached_network_image/cached_network_image.dart';

class ProductDetailScreen extends StatefulWidget {

  final String? productId;

  const ProductDetailScreen({
    super.key,
    required this.productId,
  });

  @override
  State<ProductDetailScreen> createState() =>
      _ProductDetailScreenState(

      );
}

class _ProductDetailScreenState

    extends State<ProductDetailScreen> {
  int selectedVariantIndex = 0;
  int currentImageIndex = 0;
  int quantity = 1;
  List<Map<String, String>> _comboPickedItems = []; // [{variantId, label}]
  String? _comboActivePrimary;
  late PageController _pageController;
  final ScrollController _thumbScrollController =
  ScrollController();
  late ScrollController _indicatorScrollController;
  Timer? _autoPlayTimer;



  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _indicatorScrollController = ScrollController();
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    _pageController.dispose();
    _thumbScrollController.dispose();
    _indicatorScrollController.dispose();
    super.dispose();
  }


  Map<String, List<String>> _extractOptionGroups(Product product) {
    final Map<String, List<String>> groups = {};
    for (final variant in product.variants) {
      for (final opt in variant.selectedOptions) {
        final name = opt['name']?.trim() ?? '';
        final value = opt['value']?.trim() ?? '';
        if (name.isEmpty || value.isEmpty) continue;
        if (name.toLowerCase() == 'title' &&
            value.toLowerCase() == 'default title') {
          continue;
        }
        groups.putIfAbsent(name, () => []);
        if (!groups[name]!.contains(value)) {
          groups[name]!.add(value);
        }
      }
    }
    return groups;
  }

  Map<String, String> _selectedOptionMap(ProductVariant variant) {
    final map = <String, String>{};
    for (final opt in variant.selectedOptions) {
      final name = opt['name']?.trim() ?? '';
      final value = opt['value']?.trim() ?? '';
      if (name.isNotEmpty && value.isNotEmpty) {
        map[name] = value;
      }
    }
    return map;
  }

  int _findVariantIndexForSelection(
    Product product,
    Map<String, String> desiredOptions,
    String changedOptionName,
    String changedOptionValue,
  ) {
    // 1. Exact match for all options
    for (int i = 0; i < product.variants.length; i++) {
      final optMap = _selectedOptionMap(product.variants[i]);
      bool allMatch = true;
      for (final entry in desiredOptions.entries) {
        if (optMap[entry.key] != entry.value) {
          allMatch = false;
          break;
        }
      }
      if (allMatch) return i;
    }
    // 2. Fallback: first available variant matching the tapped option
    for (int i = 0; i < product.variants.length; i++) {
      final optMap = _selectedOptionMap(product.variants[i]);
      if (optMap[changedOptionName] == changedOptionValue &&
          !product.variants[i].isOutOfStock) {
        return i;
      }
    }
    // 3. Fallback: any variant matching the tapped option
    for (int i = 0; i < product.variants.length; i++) {
      final optMap = _selectedOptionMap(product.variants[i]);
      if (optMap[changedOptionName] == changedOptionValue) {
        return i;
      }
    }
    return selectedVariantIndex;
  }

  int? _parseComboCount(String value) {
    final comboMatch = RegExp(
      r'combo\s*(?:of\s*)?(\d+)',
      caseSensitive: false,
    ).firstMatch(value);
    if (comboMatch != null) {
      final n = int.tryParse(comboMatch.group(1) ?? '');
      if (n != null && n > 1) return n;
    }
    final packMatch = RegExp(
      r'pack\s*of\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(value);
    if (packMatch != null) {
      final n = int.tryParse(packMatch.group(1) ?? '');
      if (n != null && n > 1) return n;
    }
    return null;
  }

  String? _findPackOptionName(Map<String, List<String>> optionGroups) {
    for (final entry in optionGroups.entries) {
      if (entry.value.any((v) => _parseComboCount(v) != null)) {
        return entry.key;
      }
    }
    return null;
  }

  String? _findSinglePackValue(List<String> packValues) {
    for (final v in packValues) {
      final lower = v.toLowerCase().trim();
      if (lower == 'pack of 1' ||
          lower == 'single' ||
          lower == '1' ||
          RegExp(r'^pack\s*of\s*1$').hasMatch(lower)) {
        return v;
      }
    }
    return null;
  }

  List<String> _findOtherOptionNames(
    Map<String, List<String>> optionGroups,
    String packOptionName,
  ) {
    return optionGroups.keys.where((k) => k != packOptionName).toList();
  }

  ProductVariant? _findSinglePackVariantMulti({
    required Product product,
    required String packOptionName,
    required String singlePackValue,
    required String primaryOptionName,
    required String primaryValue,
    String? secondaryOptionName,
    String? secondaryValue,
  }) {
    for (final v in product.variants) {
      final optMap = _selectedOptionMap(v);
      if (optMap[packOptionName] != singlePackValue) continue;
      if (optMap[primaryOptionName] != primaryValue) continue;
      if (secondaryOptionName != null &&
          optMap[secondaryOptionName] != secondaryValue) {
        continue;
      }
      return v;
    }
    return null;
  }

  ({
    int comboCount,
    String packOptionName,
    String singlePackValue,
    String primaryOptionName,
    List<String> primaryValues,
    String? secondaryOptionName,
    List<String> secondaryValues,
  })? _activeComboConfig(
    Product product,
    Map<String, List<String>> optionGroups,
  ) {
    if (optionGroups.length < 2 || product.variants.isEmpty) return null;
    final packOptionName = _findPackOptionName(optionGroups);
    if (packOptionName == null) return null;
    final singlePackValue =
        _findSinglePackValue(optionGroups[packOptionName] ?? []);
    if (singlePackValue == null) return null;
    final otherNames = _findOtherOptionNames(optionGroups, packOptionName);
    if (otherNames.isEmpty) return null;

    final currentSelections =
        _selectedOptionMap(product.variants[selectedVariantIndex]);
    final selectedPack = currentSelections[packOptionName] ?? '';
    final comboCount = _parseComboCount(selectedPack);
    if (comboCount == null) return null;

    final primaryName = otherNames[0];
    final primaryValues = optionGroups[primaryName] ?? [];
    if (primaryValues.isEmpty) return null;

    final secondaryName = otherNames.length >= 2 ? otherNames[1] : null;
    final secondaryValues =
        secondaryName != null ? (optionGroups[secondaryName] ?? []) : <String>[];

    return (
      comboCount: comboCount,
      packOptionName: packOptionName,
      singlePackValue: singlePackValue,
      primaryOptionName: primaryName,
      primaryValues: primaryValues,
      secondaryOptionName: secondaryName,
      secondaryValues: secondaryValues,
    );
  }

  List<Map<String, dynamic>>? _buildComboCartItems(
    Product product,
    Map<String, List<String>> optionGroups,
  ) {
    final cfg = _activeComboConfig(product, optionGroups);
    if (cfg == null) return null;
    if (_comboPickedItems.length < cfg.comboCount) return null;

    final Map<String, int> variantCounts = {};
    for (final picked in _comboPickedItems.take(cfg.comboCount)) {
      final vId = picked['variantId'] ?? '';
      if (vId.isEmpty) return null;
      variantCounts[vId] = (variantCounts[vId] ?? 0) + quantity;
    }

    return variantCounts.entries
        .map((e) => {'variantId': e.key, 'quantity': e.value})
        .toList();
  }

  Widget _buildMultiOptionSelector(
    Product product,
    Map<String, List<String>> optionGroups,
  ) {
    final currentVariant = product.variants[selectedVariantIndex];
    final currentSelections = _selectedOptionMap(currentVariant);
    final comboCfg = _activeComboConfig(product, optionGroups);
    final isMixMatchCombo = comboCfg != null;
    final packOptionName = _findPackOptionName(optionGroups);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: optionGroups.entries.expand<Widget>((entry) {
        final optionName = entry.key;
        final values = entry.value;
        final selectedValue = currentSelections[optionName] ?? '';

        // Hide secondary option row (e.g. STYLE) when in 2-step combo mode
        if (isMixMatchCombo &&
            comboCfg.secondaryOptionName != null &&
            optionName == comboCfg.secondaryOptionName) {
          return <Widget>[];
        }

        if (isMixMatchCombo && optionName == comboCfg.primaryOptionName) {
          final isTwoStep = comboCfg.secondaryOptionName != null;
          final activePrimary = (_comboActivePrimary != null &&
                  comboCfg.primaryValues.contains(_comboActivePrimary))
              ? _comboActivePrimary!
              : comboCfg.primaryValues.first;
          final itemWord = isTwoStep
              ? comboCfg.secondaryOptionName!.toUpperCase()
              : comboCfg.primaryOptionName.toUpperCase();

          return [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "CHOOSE ${comboCfg.comboCount} ${itemWord}S (${_comboPickedItems.length}/${comboCfg.comboCount})",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: Color(0xFF111827),
                          ),
                        ),
                        if (_comboPickedItems.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _comboPickedItems = [];
                              });
                            },
                            child: const Text(
                              "Clear",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFE11D48),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(comboCfg.comboCount, (slotIndex) {
                        final isFilled = slotIndex < _comboPickedItems.length;
                        if (isFilled) {
                          final val =
                              _comboPickedItems[slotIndex]['label'] ?? '';
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _comboPickedItems.removeAt(slotIndex);
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF111827),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFF111827),
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    "${slotIndex + 1}. $val",
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(0xFFCBD5E1),
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            "${slotIndex + 1}. Select ${itemWord.toLowerCase()}",
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        );
                      }),
                    ),
                    if (isTwoStep) ...[
                      const SizedBox(height: 14),
                      Text(
                        "1. SELECT ${comboCfg.primaryOptionName.toUpperCase()}",
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: comboCfg.primaryValues.map((val) {
                          final isActive = val == activePrimary;
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _comboActivePrimary = val;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? const Color(0xFF111827)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: isActive
                                      ? const Color(0xFF111827)
                                      : const Color(0xFFE2E8F0),
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                val,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isActive
                                      ? Colors.white
                                      : const Color(0xFF111827),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "2. PICK ${comboCfg.secondaryOptionName!.toUpperCase()}",
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: comboCfg.secondaryValues.map((val) {
                          final singleVar = _findSinglePackVariantMulti(
                            product: product,
                            packOptionName: comboCfg.packOptionName,
                            singlePackValue: comboCfg.singlePackValue,
                            primaryOptionName: comboCfg.primaryOptionName,
                            primaryValue: activePrimary,
                            secondaryOptionName: comboCfg.secondaryOptionName,
                            secondaryValue: val,
                          );
                          final isOutOfStock =
                              singleVar == null || singleVar.isOutOfStock;
                          final pickedCount = singleVar == null
                              ? 0
                              : _comboPickedItems
                                  .where((p) => p['variantId'] == singleVar.id)
                                  .length;
                          final shortPrimary = activePrimary
                              .replaceAll(
                                RegExp(r'Highlight\s*', caseSensitive: false),
                                '',
                              )
                              .trim();
                          final chipLabel = "$shortPrimary · $val";

                          return GestureDetector(
                            onTap: isOutOfStock
                                ? null
                                : () {
                                    setState(() {
                                      final entry = {
                                        'variantId': singleVar.id,
                                        'label': chipLabel,
                                      };
                                      if (_comboPickedItems.length <
                                          comboCfg.comboCount) {
                                        _comboPickedItems.add(entry);
                                      } else {
                                        _comboPickedItems[
                                            comboCfg.comboCount - 1] = entry;
                                      }
                                    });
                                  },
                            child: Opacity(
                              opacity: isOutOfStock ? 0.4 : 1.0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: pickedCount > 0
                                      ? const Color(0xFFF3F4F6)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: pickedCount > 0
                                        ? const Color(0xFF111827)
                                        : const Color(0xFFE2E8F0),
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      val,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF111827),
                                        decoration: isOutOfStock
                                            ? TextDecoration.lineThrough
                                            : TextDecoration.none,
                                      ),
                                    ),
                                    if (pickedCount > 0) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF111827),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          "×$pickedCount",
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ] else ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: values.map((value) {
                          final singleVar = _findSinglePackVariantMulti(
                            product: product,
                            packOptionName: comboCfg.packOptionName,
                            singlePackValue: comboCfg.singlePackValue,
                            primaryOptionName: comboCfg.primaryOptionName,
                            primaryValue: value,
                          );
                          final isOutOfStock =
                              singleVar == null || singleVar.isOutOfStock;
                          final pickedCount = singleVar == null
                              ? 0
                              : _comboPickedItems
                                  .where((p) => p['variantId'] == singleVar.id)
                                  .length;

                          return GestureDetector(
                            onTap: isOutOfStock
                                ? null
                                : () {
                                    setState(() {
                                      final entry = {
                                        'variantId': singleVar.id,
                                        'label': value,
                                      };
                                      if (_comboPickedItems.length <
                                          comboCfg.comboCount) {
                                        _comboPickedItems.add(entry);
                                      } else {
                                        _comboPickedItems[
                                            comboCfg.comboCount - 1] = entry;
                                      }
                                    });
                                  },
                            child: Opacity(
                              opacity: isOutOfStock ? 0.4 : 1.0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: pickedCount > 0
                                      ? const Color(0xFFF3F4F6)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: pickedCount > 0
                                        ? const Color(0xFF111827)
                                        : const Color(0xFFE2E8F0),
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      value,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF111827),
                                        decoration: isOutOfStock
                                            ? TextDecoration.lineThrough
                                            : TextDecoration.none,
                                      ),
                                    ),
                                    if (pickedCount > 0) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF111827),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          "×$pickedCount",
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ];
        }

        return [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    children: [
                      TextSpan(text: "${optionName.toUpperCase()} : "),
                      TextSpan(
                        text: selectedValue,
                        style: const TextStyle(
                          color: kAppPrimaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: values.map((value) {
                    final isSelected = selectedValue == value;
                    final candidateOptions =
                        Map<String, String>.from(currentSelections)
                          ..[optionName] = value;
                    final matchIndex = _findVariantIndexForSelection(
                      product,
                      candidateOptions,
                      optionName,
                      value,
                    );
                    final isOutOfStock =
                        product.variants[matchIndex].isOutOfStock;

                    return GestureDetector(
                      onTap: isOutOfStock
                          ? null
                          : () {
                              setState(() {
                                selectedVariantIndex = matchIndex;
                                currentImageIndex = 0;
                                if (optionName == packOptionName) {
                                  _comboPickedItems = [];
                                  _comboActivePrimary = null;
                                }
                              });
                              if (_pageController.hasClients) {
                                _pageController.animateToPage(
                                  0,
                                  duration: const Duration(milliseconds: 400),
                                  curve: Curves.easeInOut,
                                );
                              }
                            },
                      child: Opacity(
                        opacity: isOutOfStock ? 0.45 : 1.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? kAppPrimaryColor
                                : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected
                                  ? kAppPrimaryColor
                                  : Colors.grey.shade300,
                            ),
                          ),
                          child: Text(
                            value,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? Colors.white : Colors.black87,
                              decoration: isOutOfStock
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ];
      }).toList(),
    );
  }

  String _getPreviewText(String html, {int wordLimit = 40}) {
    final plainText = html
        .replaceAll(RegExp(r'<[^>]*>'), '') // remove html tags
        .replaceAll('&nbsp;', ' ')
        .trim();

    final words = plainText.split(RegExp(r'\s+'));

    if (words.length <= wordLimit) {
      return plainText;
    }



    return "${words.take(wordLimit).join(' ')}...";
  }
  void _showFullDescription(String html) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius:
        BorderRadius.vertical(
            top: Radius.circular(20)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          builder: (_, controller) {
            return Padding(
              padding:
              const EdgeInsets.all(16),
              child: Column(
                children: [
                  Container(
                    width: 50,
                    height: 5,
                    decoration:
                    BoxDecoration(
                      color:
                      Colors.grey.shade300,
                      borderRadius:
                      BorderRadius
                          .circular(10),
                    ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    "Product Details",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight:
                      FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 16),

                  Expanded(
                    child:
                    SingleChildScrollView(
                      controller: controller,
                      child: Html(
                        data: html,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _scrollIndicatorToCenter(int itemCount) {
    if (!_indicatorScrollController.hasClients) return;

    const double dotFullWidth = 16; // size + margin
    const double visibleWidth = 80; // indicator strip width

    double targetOffset =
        (currentImageIndex * dotFullWidth) - (visibleWidth / 2) + (dotFullWidth / 2);

    targetOffset = targetOffset.clamp(
      0,
      _indicatorScrollController.position.maxScrollExtent,
    );

    _indicatorScrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }


  void _startAutoplay(List<String> images) {
    if (_autoPlayTimer != null || images.length <= 1) return;

    _autoPlayTimer = Timer.periodic(
      const Duration(seconds: 3),
          (_) {
        if (!mounted) return;

        int next =
            (currentImageIndex + 1) % images.length;

        _pageController.animateToPage(
          next,
          duration:
          const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      },
    );
  }
  String getNumericProductId(String gid) {
    return gid.split('/').last;
  }

  Widget buildReviews(String productGid) {

    final productId = getNumericProductId(productGid);

    return FutureBuilder(
      future: ReviewService.fetchProductReviews(productId),
      builder: (context, snapshot) {

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (!snapshot.hasData || (snapshot.data as List).isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text("No reviews yet"),
          );
        }

        final reviews = snapshot.data as List;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              const SizedBox(height: 20),

              const Center(
                child: Text(
                  "Customer Reviews",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: reviews.length,
                itemBuilder: (context, index) {

                  final review = reviews[index];

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        /// Stars
                        Row(
                          children: List.generate(
                            review["rating"],
                                (i) => const Icon(
                              Icons.star,
                              color: kAppPrimaryColor,
                              size: 18,
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        /// Reviewer Name
                        Text(
                          review["reviewer"]["name"],
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 6),

                        /// Review Comment
                        Text(
                          review["body"] ?? "",
                          style: const TextStyle(
                            fontSize: 14,
                          ),
                        ),

                        const Divider(height: 30),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {

    Widget buildPremiumIndicator(List<String> images) {
      if (images.length <= 1) return const SizedBox();

      return Center(
        child: SizedBox(
          width: 80,
          height: 14,
          child: ListView.builder(
            controller: _indicatorScrollController,
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: images.length,
            itemBuilder: (context, index) {
              final difference = (currentImageIndex - index).abs();

              double size;
              Color color;

              if (difference == 0) {
                size = 8; // active
                color = const Color(0xFFE91E63);
              } else if (difference == 1) {
                size = 6; // adjacent
                color = Colors.grey.shade600;
              } else {
                size = 4; // others
                color = Colors.grey.shade400;
              }

              return AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                ),
              );
            },
          ),
        ),
      );
    }

    return Query(
      options: QueryOptions(
        document: gql(productDetailQuery),
        variables: {"id": widget.productId},
      ),
      builder: (result, {refetch, fetchMore}) {
        if (result.isLoading) {
          return const Scaffold(
            body: ProductDetailSkeleton(),
          );
        }
        if (result.hasException) {
          return Scaffold(
            body: Center(
              child: Text(result.exception.toString()),
            ),
          );
        }

        final productJson = result.data!['product'];
        final product =
        Product.fromJson(productJson);

        final selectedVariant =
        product.variants[selectedVariantIndex];

        /// 🔥 Variant Image Priority Logic
        List<String> images = [];

        if (selectedVariant.image != null &&
            selectedVariant.image!.isNotEmpty) {
          images = [
            selectedVariant.image!,
            ...product.images.where(
                  (img) =>
              img != selectedVariant.image,
            ),
          ];
        } else {
          images = product.images.isNotEmpty
              ? product.images
              : [product.image];
        }

        for (var img in images.take(3)) {
          precacheImage(
            CachedNetworkImageProvider(img),
            context,
          );
        }

        _startAutoplay(images);

        final hasDiscount =
            selectedVariant.compareAt != null &&
                selectedVariant.compareAt! >
                    selectedVariant.price;

        final discountPercent = hasDiscount
            ? (((selectedVariant.compareAt! -
            selectedVariant.price) /
            selectedVariant.compareAt!) *
            100)
            .round()
            : 0;

        return Scaffold(
          appBar: InnerPageAppBar(
            title: "",

          ),
          backgroundColor: Colors.white,

          body: SingleChildScrollView(
            padding:
            const EdgeInsets.only(bottom: 110),
            child: Column(
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [

                /// MAIN IMAGE SLIDER
                SizedBox(
                  height: 400,
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: images.length,
                    onPageChanged: (index) {
                      setState(() {
                        currentImageIndex = index;
                      });

                      _scrollIndicatorToCenter(images.length);

                      if (images.length > 5) {
                        _thumbScrollController
                            .animateTo(
                          index * 70,
                          duration:
                          const Duration(
                              milliseconds:
                              300),
                          curve:
                          Curves.easeInOut,
                        );
                      }
                    },
                    itemBuilder: (context, index) {
                      return CachedNetworkImage(
                        imageUrl: images[index],
                        fit: BoxFit.cover,
                        width: double.infinity,
                        memCacheWidth: (MediaQuery.of(context).size.width * 2).toInt(),
                        placeholder: (_, __) => Container(
                          color: Colors.grey.shade200,
                        ),
                        errorWidget: (_, __, ___) =>
                        const Icon(Icons.broken_image),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 8),

                /// DOT INDICATOR
                buildPremiumIndicator(images),

                const SizedBox(height: 8),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [

                    /// ───── BRAND + TITLE + PRICE ─────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [

                          if (product.brandTitle != null &&
                              product.brandTitle!.isNotEmpty)
                            Text(
                              product.brandTitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF01040C),
                                decoration: TextDecoration.underline,
                              ),
                            ),

                          const SizedBox(height: 5),

                          /// TITLE
                          Text(
                            product.title,
                            style: const TextStyle(
                              fontSize: 16,
                            ),
                          ),

                          const SizedBox(height: 5),

                          /// PRICE
                          Row(
                            children: [
                              Text(
                                "₹${selectedVariant.price.toStringAsFixed(2)}",
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF000000),
                                ),
                              ),
                              if (hasDiscount) ...[
                                const SizedBox(width: 8),
                                Text(
                                  "₹${selectedVariant.compareAt!.toStringAsFixed(2)}",
                                  style: const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  "$discountPercent% OFF",
                                  style: const TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ],
                          ),

                        ],
                      ),
                    ),

                    const SizedBox(height: 5),
                    const Divider(thickness: 0.5, color: Color(0xFFE5E5E5)),

                    /// ───── VARIANTS ─────
                    if (product.variantCount > 1)
                      Builder(
                        builder: (context) {
                          final optionGroups = _extractOptionGroups(product);
                          if (optionGroups.length > 1) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: _buildMultiOptionSelector(product, optionGroups),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [

                                RichText(
                                  text: TextSpan(
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black,
                                    ),
                                    children: [
                                      const TextSpan(text: "Select Variant : "),
                                      TextSpan(
                                        text: product.variants[selectedVariantIndex].title,
                                        style: const TextStyle(
                                          color: kAppPrimaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 14),

                                SizedBox(
                                  height: 60,
                                  child: ListView.builder(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: product.variantCount,
                                    itemBuilder: (context, index) {

                                      final variant = product.variants[index];
                                      final isSelected = selectedVariantIndex == index;
                                      final hasImage =
                                          variant.image != null && variant.image!.isNotEmpty;

                                      final isOutOfStock =
                                      !(variant.availableForSale ?? true);

                                      return GestureDetector(
                                        onTap: isOutOfStock
                                            ? null
                                            : () {
                                          setState(() {
                                            selectedVariantIndex = index;
                                            currentImageIndex = 0;
                                          });

                                          _pageController.animateToPage(
                                            0,
                                            duration: const Duration(milliseconds: 400),
                                            curve: Curves.easeInOut,
                                          );
                                        },
                                        child: Opacity(
                                          opacity: isOutOfStock ? 0.5 : 1,
                                          child: Stack(
                                            children: [
                                              Container(
                                                width: 60,
                                                height: 60,
                                                margin: const EdgeInsets.only(right: 5),
                                                decoration: BoxDecoration(
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: isSelected
                                                        ? kAppPrimaryColor
                                                        : Colors.grey.shade300,
                                                  ),
                                                ),
                                                child: ClipRRect(
                                                  borderRadius: BorderRadius.circular(8),
                                                  child: hasImage
                                                      ? CachedNetworkImage(
                                                    imageUrl: variant.image!,
                                                    fit: BoxFit.contain,
                                                    memCacheWidth: 300,
                                                    placeholder: (_, __) => Container(
                                                      color: Colors.grey.shade200,
                                                    ),
                                                    errorWidget: (_, __, ___) =>
                                                    const Icon(Icons.broken_image),
                                                  )
                                                      : Center(
                                                    child: Text(
                                                      variant.title,
                                                      textAlign: TextAlign.center,
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w600,
                                                        color: isSelected
                                                            ? kAppPrimaryColor
                                                            : Colors.black87,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),

                                              // ❌ Overlay when out of stock
                                              if (isOutOfStock)
                                                Positioned.fill(
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      color: Colors.white.withOpacity(0.6),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: const Center(
                                                      child: Icon(
                                                        Icons.close,
                                                        color: Colors.red,
                                                        size: 28,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                    const SizedBox(height: 5),
                    const Divider(thickness: 0.5, color: Color(0xFFE5E5E5)),

                    /// ───── SELLER ─────
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.black,
                          ),
                          children: [
                            TextSpan(text: "Sold By : ",
                              style: TextStyle(
                                 color: Color(0xFF727272),
                              ),
                            ),
                            TextSpan(
                              text: "Makeup Mystery",
                              style: TextStyle(

                              ),
                            ),
                          ],
                        ),
                      ),
                    ),


                    const SizedBox(height: 10),
                    const Divider(thickness: 10, color: Color(0xFFf3f3f3)),
                    /// ───── TRUST SECTION ─────
                    Container(
                      width: double.infinity,
                      color: const Color(0xFFFFFFFF),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [

                          /// Authorised Dealer
                          Expanded(
                            child: Column(
                              children: const [
                                Icon(
                                  Icons.verified_user_outlined,
                                  size: 20,
                                  color: kAppPrimaryColor,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  "Authorised Dealer",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,

                                  ),
                                ),
                              ],
                            ),
                          ),

                          /// Fast Delivery
                          Expanded(
                            child: Column(
                              children: const [
                                Icon(
                                  Icons.local_shipping_outlined,
                                  size: 20,
                                  color: kAppPrimaryColor,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  "Fast Delivery",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,

                                  ),
                                ),
                              ],
                            ),
                          ),

                          /// Orders Shipped
                          Expanded(
                            child: Column(
                              children: const [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  size: 20,
                                  color: kAppPrimaryColor,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  "25k+ Orders Shipped",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,

                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(thickness: 10, color: Color(0xFFf3f3f3)),
                    const SizedBox(height: 10),

                    /// ───── DESCRIPTION ─────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [

                          const Text(
                            "Product Details :",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 12),

                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [

                                if (product.descriptionHtml.isNotEmpty) ...[
                                  Text(
                                    _getPreviewText(product.descriptionHtml, wordLimit: 35),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.6,
                                      color: Colors.black87,
                                    ),
                                  ),

                                  const SizedBox(height: 10),

                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: GestureDetector(
                                      onTap: () {
                                        _showFullDescription(product.descriptionHtml);
                                      },
                                      child: const Text(
                                        "Read More →",
                                        style: TextStyle(
                                          color: kAppPrimaryColor,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ] else
                                  const Text(
                                    "No description available.",
                                    style: TextStyle(color: Colors.grey),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),
                    const Divider(thickness: 10, color: Color(0xFFf3f3f3)),
                    const SizedBox(height: 10),
                    /// ───── SLIDERS (FULL WIDTH) ─────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      child: ProductHorizontalSlider(
                        productId: product.id,
                        title: "More Like This",
                      ),
                    ),
                    const SizedBox(height: 30),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                      child: ProductHorizontalSlider(
                      productId: product.id,
                      title: "Related Products",
                      useCollectionLogic: true,
                    ),
                    ),

                    const SizedBox(height: 30),

                   // buildReviews(product.id),

                  ],
                )
              ],
            ),
          ),

          bottomNavigationBar: Builder(
            builder: (context) {
              final optGroups = _extractOptionGroups(product);
              final comboCfg = _activeComboConfig(product, optGroups);
              final remaining = comboCfg == null
                  ? 0
                  : (comboCfg.comboCount - _comboPickedItems.length)
                      .clamp(0, comboCfg.comboCount);
              return ProductBottomBar(
                product: product,
                selectedVariantId: selectedVariant.id,
                quantity: quantity,
                comboVariantItems: _buildComboCartItems(product, optGroups),
                comboRemainingCount: remaining,
                comboOptionLabel: comboCfg?.secondaryOptionName ??
                    comboCfg?.primaryOptionName ??
                    'SHADE',
              );
            },
          ),
        );
      },
    );
  }


}
