import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_format_utils.dart';
import '../../core/providers/order_provider.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/shimmer_loading_list.dart';
import 'order_details_screen.dart';

class OrdersScreen extends StatefulWidget {
  final bool embedded;
  final bool showOnlyActive;
  final String? fixedCategory;

  const OrdersScreen({
    super.key,
    this.embedded = false,
    this.showOnlyActive = false,
    this.fixedCategory,
  });

  @override
  State<OrdersScreen> createState() => OrdersScreenState();
}

class OrdersScreenState extends State<OrdersScreen> {
  List<OrderStatus?> get _filters {
    if (widget.showOnlyActive) {
      return const [
        null,
        OrderStatus.pending,
        OrderStatus.processing,
      ];
    }
    return const [
      null,
      OrderStatus.pending,
      OrderStatus.processing,
      OrderStatus.completed,
      OrderStatus.cancelled,
    ];
  }

  String _getFilterLabel(OrderStatus? status) {
    if (status == null) return 'all'.tr();
    return status.label;
  }

  OrderStatus? _selectedStatus;
  String _selectedCategory = 'all';
  Timer? _pollingTimer;
  Timer? _countdownTimer;

  bool _matchesCategory(OrderModel order) {
    switch (_selectedCategory) {
      case 'nursing':
        return order.isNursing;
      case 'lab':
        return order.isLab;
      case 'pharmacy':
        return order.isPharmacy;
      case 'all':
      default:
        return true;
    }
  }

  TextStyle _kStyle({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.normal,
    Color color = const Color(0xFF0F172A),
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'Rabar',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }

  bool _isPollingInFlight = false;

  @override
  void initState() {
    super.initState();
    if (widget.fixedCategory != null) {
      _selectedCategory = widget.fixedCategory!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<OrderProvider>().fetchOrders();
    });
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted || _isPollingInFlight) return;
      final provider = context.read<OrderProvider>();
      final hasActive = provider.orders.any((o) => o.status.isActive);
      if (!hasActive && provider.orders.isNotEmpty) return;
      _isPollingInFlight = true;
      try {
        await provider.fetchOrders(silent: true);
      } finally {
        _isPollingInFlight = false;
      }
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasLiveCountdown = context.read<OrderProvider>().orders.any(
            (o) => o.status.isActive && o.estimatedReadyAt != null,
          );
      if (hasLiveCountdown) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(OrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fixedCategory != oldWidget.fixedCategory &&
        widget.fixedCategory != null) {
      setState(() {
        _selectedCategory = widget.fixedCategory!;
      });
    }
  }

  void refresh() {
    if (mounted) context.read<OrderProvider>().fetchOrders();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final content = _buildContent(isDark);

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    size: 16,
                  ),
                ),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: Text(
          'my_orders'.tr(),
          style: _kStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: content,
    );
  }

  Widget _buildContent(bool isDark) {
    return Consumer<OrderProvider>(
      builder: (context, orderProvider, child) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.fixedCategory == null) ...[
              const SizedBox(height: 6),
              _buildServiceCategoryChips(isDark, orderProvider),
            ],
            const SizedBox(height: 10),
            _buildFilterChips(isDark),
            const SizedBox(height: 14),
            Expanded(
              child: _buildOrdersList(isDark, orderProvider),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrdersList(bool isDark, OrderProvider orderProvider) {
    if (orderProvider.isLoading && !orderProvider.hasLoadedOnce) {
      return const ShimmerLoadingList();
    }

    if (orderProvider.error != null && orderProvider.orders.isEmpty) {
      return _buildErrorState(orderProvider, isDark);
    }

    final orders = orderProvider.orders.where((order) {
      if (widget.showOnlyActive && !order.status.isActive) {
        return false;
      }
      final matchesStatus = _selectedStatus == null || order.status == _selectedStatus;
      final matchesCategory = _matchesCategory(order);
      return matchesStatus && matchesCategory;
    }).toList();

    if (orders.isEmpty) {
      final isFiltered = (_selectedStatus != null ||
              (_selectedCategory != 'all' && widget.fixedCategory == null)) &&
          orderProvider.orders.any((o) => _matchesCategory(o));
      return RefreshIndicator(
        onRefresh: orderProvider.fetchOrders,
        child: _buildEmptyState(
          isFiltered: isFiltered,
          isDark: isDark,
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: orderProvider.fetchOrders,
      child: ListView.builder(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          widget.embedded
              ? AppInsets.floatingBottomOffset(
                    context,
                    fallback: 16,
                    extraAboveBar: 8,
                  ) +
                  86
              : AppInsets.scrollableBottomClearance(context, extra: 24),
        ),
        itemCount: orders.length,
        itemBuilder: (context, index) => _buildOrderCard(orders[index], index, isDark),
      ),
    );
  }

  Widget _buildServiceCategoryChips(bool isDark, OrderProvider provider) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final baseOrders = widget.showOnlyActive
        ? provider.orders.where((o) => o.status.isActive).toList()
        : provider.orders;

    final totalCount = baseOrders.length;
    final nursingCount = baseOrders.where((o) => o.isNursing).length;
    final labCount = baseOrders.where((o) => o.isLab).length;
    final pharmacyCount = baseOrders.where((o) => o.isPharmacy).length;

    final categories = [
      _CategoryOption(
        id: 'all',
        label: 'category_all'.tr(),
        icon: Iconsax.element_4,
        color: const Color(0xFF3B82F6),
        count: totalCount,
      ),
      _CategoryOption(
        id: 'nursing',
        label: 'category_nursing'.tr(),
        icon: Iconsax.health,
        color: const Color(0xFF10B981),
        count: nursingCount,
      ),
      _CategoryOption(
        id: 'lab',
        label: 'category_lab'.tr(),
        icon: Iconsax.d_cube_scan,
        color: const Color(0xFF8B5CF6),
        count: labCount,
      ),
      if (pharmacyCount > 0)
        _CategoryOption(
          id: 'pharmacy',
          label: 'category_pharmacy'.tr(),
          icon: Iconsax.shop,
          color: const Color(0xFF0D9488),
          count: pharmacyCount,
        ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: categories.map((cat) {
          final isSelected = _selectedCategory == cat.id;

          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: InkWell(
              onTap: () {
                if (_selectedCategory != cat.id) {
                  setState(() => _selectedCategory = cat.id);
                }
              },
              borderRadius: BorderRadius.circular(16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? cat.color : cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected ? cat.color : borderColor,
                    width: 1.2,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: cat.color.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      cat.icon,
                      size: 15,
                      color: isSelected ? Colors.white : cat.color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      cat.label,
                      style: _kStyle(
                        color: isSelected
                            ? Colors.white
                            : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      ),
                    ),
                    if (cat.count > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : (isDark
                                  ? const Color(0xFF334155)
                                  : cat.color.withValues(alpha: 0.1)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${cat.count}',
                          style: _kStyle(
                            color: isSelected ? Colors.white : cat.color,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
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
    );
  }

  Widget _buildFilterChips(bool isDark) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: List.generate(_filters.length, (index) {
          final status = _filters[index];
          final isSelected = _selectedStatus == status;

          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: InkWell(
              onTap: () => setState(() => _selectedStatus = status),
              borderRadius: BorderRadius.circular(16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF3B82F6) : cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF3B82F6) : borderColor,
                    width: 1.2,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: const Color(0xFF3B82F6).withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Text(
                  _getFilterLabel(status),
                  style: _kStyle(
                    color: isSelected
                        ? Colors.white
                        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildOrderCard(OrderModel order, int index, bool isDark) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final estDuration = order.localizedEstimatedDuration(context);
    final remainingDuration = order.localizedRemainingDuration(context);
    final liveBadgeText = remainingDuration != null
        ? '${'remaining_time'.tr()}: $remainingDuration'
        : (estDuration != null ? '${'estimated_time'.tr()}: $estDuration' : null);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => OrderDetailsScreen(order: order),
            ),
          );
          if (mounted) refresh();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Service Gradient Icon
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      order.iconColor,
                      order.iconColor.withValues(alpha: 0.8),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: order.iconColor.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(order.icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),

              // Title and Date/Status
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.localizedTitle(context),
                      style: _kStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Status Badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: order.statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            order.localizedStatusLabel(context),
                            style: _kStyle(
                              color: order.statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (liveBadgeText != null && order.status.isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  remainingDuration != null ? Iconsax.timer_1 : Iconsax.clock,
                                  size: 11,
                                  color: const Color(0xFF0284C7),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    liveBadgeText,
                                    style: _kStyle(
                                      color: const Color(0xFF0284C7),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (order.visitReport != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF059669).withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Iconsax.clipboard_tick,
                                  size: 11,
                                  color: Color(0xFF059669),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'visit_report_badge_ready'.tr(),
                                  style: _kStyle(
                                    color: const Color(0xFF059669),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Text(
                          DateFormatUtils.formatLocalizedDateTime12(
                            order.date,
                            localeCode: context.locale.languageCode,
                          ),
                          style: _kStyle(
                            color: const Color(0xFF94A3B8),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Price and Chevron
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Currency.format(order.price),
                    style: _kStyle(
                      color: const Color(0xFF2563EB),
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Iconsax.arrow_left_2,
                      size: 14,
                      color: isDark ? Colors.white70 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).animate(delay: (40 * index).ms).fadeIn().slideY(begin: 0.05, end: 0);
  }

  Widget _buildEmptyState({required bool isFiltered, required bool isDark}) {
    String emptyTitle;
    String emptyHint;

    if (isFiltered) {
      emptyTitle = 'no_orders_in_filter'.tr();
      emptyHint = 'no_orders_in_filter'.tr();
    } else if (widget.fixedCategory == 'lab') {
      emptyTitle = widget.showOnlyActive
          ? 'no_active_lab_orders'.tr()
          : 'no_lab_orders'.tr();
      emptyHint = 'no_active_lab_orders_hint'.tr();
    } else if (widget.fixedCategory == 'nursing') {
      emptyTitle = widget.showOnlyActive
          ? 'no_active_nursing_orders'.tr()
          : 'no_nursing_orders'.tr();
      emptyHint = 'no_active_nursing_orders_hint'.tr();
    } else {
      emptyTitle = widget.showOnlyActive
          ? 'no_active_orders'.tr()
          : 'no_orders'.tr();
      emptyHint = widget.showOnlyActive
          ? 'no_active_orders_hint'.tr()
          : 'no_orders_hint'.tr();
    }

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight,
            minWidth: constraints.maxWidth,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Icon(
                        widget.fixedCategory == 'lab'
                            ? Iconsax.d_cube_scan
                            : (widget.fixedCategory == 'nursing'
                                ? Iconsax.health
                                : Iconsax.receipt_2_1),
                        size: 38,
                        color: const Color(0xFF3B82F6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    emptyTitle,
                    textAlign: TextAlign.center,
                    style: _kStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    emptyHint,
                    textAlign: TextAlign.center,
                    style: _kStyle(
                      color: const Color(0xFF94A3B8),
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(OrderProvider provider, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Iconsax.warning_2, size: 48, color: Color(0xFFEF4444)),
            const SizedBox(height: 16),
            Text(
              'orders_load_failed'.tr(),
              style: _kStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: provider.fetchOrders,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text('retry'.tr(), style: _kStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryOption {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final int count;

  const _CategoryOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    required this.count,
  });
}