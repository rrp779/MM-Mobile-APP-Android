import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../config/backend_config.dart';
import '../providers/auth_provider.dart';

class CustomerWalletScreen extends StatefulWidget {
  const CustomerWalletScreen({super.key});

  @override
  State<CustomerWalletScreen> createState() => _CustomerWalletScreenState();
}

class _CustomerWalletScreenState extends State<CustomerWalletScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  bool _isRedeeming = false;
  String? _error;

  int _pointsBalance = 0;
  double _rupeeValue = 0;
  double _walletBalanceInr = 0;
  List<Map<String, dynamic>> _transactions = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: 1);
    _fetchWallet();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Map<String, String> _customerQueryParams() {
    final auth = context.read<AuthProvider>();
    final customer = auth.customer;
    final params = <String, String>{};
    if (customer != null) {
      final id = (customer['id'] ?? '').toString().trim();
      final email = (customer['email'] ?? '').toString().trim();
      final phone = (customer['phone'] ?? '').toString().trim();
      if (id.isNotEmpty) params['customerId'] = id;
      if (email.isNotEmpty) params['email'] = email;
      if (phone.isNotEmpty) params['phone'] = phone;
    }
    return params;
  }

  Future<void> _fetchWallet() async {
    final params = _customerQueryParams();
    if (params.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'Please sign in to view your Makeup Mystery Rewards.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final uri = Uri.parse('${BackendConfig.baseUrl}/rewards/wallet')
          .replace(queryParameters: params);
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _pointsBalance = (data['pointsBalance'] as num?)?.toInt() ?? 0;
            _rupeeValue = (data['rupeeValue'] as num?)?.toDouble() ?? 0;
            _walletBalanceInr =
                (data['walletBalanceInr'] as num?)?.toDouble() ?? 0;
            _transactions = (data['transactions'] as List? ?? [])
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _error = 'Could not load rewards right now.';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Network error. Pull down to retry.';
        });
      }
    }
  }

  Future<void> _redeemPoints() async {
    final redeemable = (_pointsBalance ~/ 100) * 100;
    if (redeemable < 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You need at least 100 points (₹1) to redeem.'),
        ),
      );
      return;
    }

    setState(() => _isRedeeming = true);
    try {
      final params = _customerQueryParams();
      final res = await http
          .post(
            Uri.parse('${BackendConfig.baseUrl}/rewards/redeem'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({...params, 'points': redeemable}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && data['discountCode'] != null) {
        final code = data['discountCode'].toString();
        final inr = data['discountInr'];
        await Clipboard.setData(ClipboardData(text: code));
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Reward Code Created!'),
              content: Text(
                'Code: $code (₹$inr OFF)\n\nCopied to clipboard — paste it in your Cart to apply the discount!',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        await _fetchWallet();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(data['error']?.toString() ?? 'Redeem failed')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to redeem points. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isRedeeming = false);
    }
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${dt.day} ${months[dt.month - 1]}, ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        iconTheme: const IconThemeData(color: Colors.black),
        title: const Text(
          'My Wallet',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFFFC2779),
          unselectedLabelColor: const Color(0xFF6B7280),
          indicatorColor: const Color(0xFFFC2779),
          indicatorWeight: 2.5,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          tabs: const [
            Tab(text: 'MM Wallet'),
            Tab(text: 'MM Rewards'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF6B7280)),
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildWalletTab(),
                    _buildRewardsTab(),
                  ],
                ),
    );
  }

  Widget _buildWalletTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFECEEF1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.account_balance_wallet,
                        color: Color(0xFFFC2779), size: 22),
                    SizedBox(width: 8),
                    Text(
                      'MM Wallet Balance',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Text(
                  '₹${_walletBalanceInr.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.flash_on, size: 16, color: Color(0xFF64748B)),
                      SizedBox(width: 8),
                      Text('Instant refunds', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                  SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.local_offer_outlined,
                          size: 16, color: Color(0xFF64748B)),
                      SizedBox(width: 8),
                      Text('Special offers & quick checkout',
                          style: TextStyle(fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Please note',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 6),
            const Text(
              '• Reward points expire 1 year from date of credit.\n'
              '• 100 Reward Points = ₹1 discount on orders.\n'
              '• Wallet credits cannot be transferred to a bank account.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF6B7280),
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRewardsTab() {
    return RefreshIndicator(
      onRefresh: _fetchWallet,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFECEEF1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.stars_rounded,
                            color: Color(0xFFFC2779), size: 22),
                        const SizedBox(width: 8),
                        Text(
                          'MM Rewards ($_pointsBalance points)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '₹${_rupeeValue.toStringAsFixed(_rupeeValue % 1 == 0 ? 0 : 2)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111827),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: (_pointsBalance >= 100 && !_isRedeeming)
                        ? _redeemPoints
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFC2779),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _isRedeeming
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _pointsBalance >= 100
                                ? 'Redeem ${(_pointsBalance ~/ 100) * 100} Points (₹${_pointsBalance ~/ 100} OFF)'
                                : 'Earn 100 points to redeem (100 pts = ₹1)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Transaction History',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 10),
          if (_transactions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No reward transactions yet.',
                  style: TextStyle(color: Color(0xFF6B7280)),
                ),
              ),
            )
          else
            ..._transactions.map((txn) {
              final pts = (txn['points'] as num?)?.toInt() ?? 0;
              final inr = (txn['rupeeValue'] as num?)?.toDouble() ?? 0;
              final isCredit = pts >= 0;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFECEEF1)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.card_giftcard,
                        color: Color(0xFFFC2779),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (txn['title'] ?? txn['type'] ?? 'Reward').toString(),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            (txn['referenceId'] ?? '').toString(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Txn ID ${txn['txnId'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${isCredit ? '+' : '-'}₹${inr.abs().toStringAsFixed(inr % 1 == 0 ? 0 : 2)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isCredit
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFE11D48),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatDate(txn['createdAt']?.toString()),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                        Text(
                          '${pts.abs()} points',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
