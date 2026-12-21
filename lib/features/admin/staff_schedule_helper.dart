/// Pure helpers for staff weekly schedule resolution, shift classification,
/// role filtering (`all`, `lab`, `nurse`), and dynamic per-day shift tabs.
class ShiftTabInfo {
  final String key;
  final int count;
  final String? startTime;
  final String? endTime;

  const ShiftTabInfo({
    required this.key,
    required this.count,
    this.startTime,
    this.endTime,
  });
}

class StaffScheduleHelper {
  const StaffScheduleHelper._();

  static const String roleAll = 'all';
  static const String roleLab = 'lab';
  static const String roleNurse = 'nurse';

  static const List<String> roleFilters = [roleAll, roleLab, roleNurse];

  static const String attendanceAll = 'all';
  static const String attendanceOnline = 'online';
  static const String attendanceOnShift = 'on_shift';
  static const String attendanceLeave = 'leave';
  static const String attendanceAbsent = 'absent';

  static const List<String> attendanceFilters = [
    attendanceAll,
    attendanceOnline,
    attendanceOnShift,
    attendanceLeave,
    attendanceAbsent,
  ];

  static const String shiftAll = 'all';
  static const String shiftMorning = 'morning';
  static const String shiftEvening = 'evening';
  static const String shiftNight = 'night';
  static const String shiftFullFlex = 'full_flex';
  static const String shiftCustom = 'custom';

  static const List<String> canonicalShiftOrder = [
    shiftMorning,
    shiftEvening,
    shiftNight,
    shiftFullFlex,
    shiftCustom,
  ];

  /// Ordered Saturday -> Friday to match local Kurdish/Iraqi work weeks.
  static const List<String> saturdayToFridayDays = [
    'Saturday',
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  ];

  static const Map<String, String> dayTranslationKeys = {
    'Saturday': 'admin_staff_schedule_day_saturday',
    'Sunday': 'admin_staff_schedule_day_sunday',
    'Monday': 'admin_staff_schedule_day_monday',
    'Tuesday': 'admin_staff_schedule_day_tuesday',
    'Wednesday': 'admin_staff_schedule_day_wednesday',
    'Thursday': 'admin_staff_schedule_day_thursday',
    'Friday': 'admin_staff_schedule_day_friday',
  };

  static const List<(String, String)> orderedWeekShort = [
    ('Saturday', 'admin_staff_schedule_day_short_sat'),
    ('Sunday', 'admin_staff_schedule_day_short_sun'),
    ('Monday', 'admin_staff_schedule_day_short_mon'),
    ('Tuesday', 'admin_staff_schedule_day_short_tue'),
    ('Wednesday', 'admin_staff_schedule_day_short_wed'),
    ('Thursday', 'admin_staff_schedule_day_short_thu'),
    ('Friday', 'admin_staff_schedule_day_short_fri'),
  ];

  static String roleTranslationKey(String roleFilter) => switch (roleFilter) {
        roleLab => 'admin_staff_schedule_role_lab',
        roleNurse => 'admin_staff_schedule_role_nurse',
        _ => 'admin_staff_schedule_filter_all',
      };

  static String shiftTitleKey(String? shiftKey) => switch (shiftKey) {
        shiftMorning => 'admin_staff_schedule_shift_morning_title',
        shiftEvening => 'admin_staff_schedule_shift_evening_title',
        shiftNight => 'admin_staff_schedule_shift_night_title',
        shiftFullFlex => 'admin_staff_schedule_shift_full_title',
        shiftAll => 'admin_staff_schedule_all_shifts',
        _ => 'admin_staff_schedule_shift_custom',
      };

  static (String start, String end)? shiftPresetBounds(String shiftKey) =>
      switch (shiftKey) {
        shiftMorning => ('08:00', '16:00'),
        shiftEvening => ('16:00', '00:00'),
        shiftNight => ('00:00', '08:00'),
        shiftFullFlex => ('08:00', '22:00'),
        _ => null,
      };

  static String _hhmm(dynamic raw, String fallback) {
    final s = (raw ?? '').toString().trim();
    if (s.length >= 5 && s[2] == ':') {
      return s.substring(0, 5);
    }
    return fallback;
  }

  /// Mirrors `ProviderSlotService::classifyShift` on the Laravel backend.
  static String classifyShift(dynamic startRaw, dynamic endRaw) {
    final s = _hhmm(startRaw, '');
    final e = _hhmm(endRaw, '');
    return switch ('$s-$e') {
      '00:00-08:00' => shiftNight,
      '08:00-16:00' => shiftMorning,
      '16:00-00:00' => shiftEvening,
      '08:00-22:00' => shiftFullFlex,
      _ => shiftCustom,
    };
  }

  static bool matchesRoleFilter(Map<String, dynamic> driver, String roleFilter) {
    if (roleFilter == roleAll) return true;
    final role = (driver['applicant_role'] ?? '').toString().toLowerCase().trim();
    final scope = (driver['service_scope'] ?? '').toString().toLowerCase().trim();

    if (roleFilter == roleLab) {
      return role == 'phlebotomist' ||
          role == 'both' ||
          role == 'lab' ||
          scope == 'lab_sample';
    }
    if (roleFilter == roleNurse) {
      return role == 'mobile_nurse' || role == 'both' || role == 'nurse';
    }
    return true;
  }

  static int countForRole(List<Map<String, dynamic>> drivers, String roleFilter) {
    return drivers.where((d) => matchesRoleFilter(d, roleFilter)).length;
  }

  static String resolveTodayDayOfWeek(
    List<Map<String, dynamic>> drivers, {
    DateTime? now,
  }) {
    for (final d in drivers) {
      final raw = (d['today_day_of_week'] ?? '').toString().trim();
      if (saturdayToFridayDays.contains(raw)) {
        return raw;
      }
    }
    final dt = now ?? DateTime.now();
    return switch (dt.weekday) {
      DateTime.saturday => 'Saturday',
      DateTime.sunday => 'Sunday',
      DateTime.monday => 'Monday',
      DateTime.tuesday => 'Tuesday',
      DateTime.wednesday => 'Wednesday',
      DateTime.thursday => 'Thursday',
      DateTime.friday => 'Friday',
      _ => 'Saturday',
    };
  }

  /// Resolves the normalized per-day schedule metadata for [dayOfWeek].
  static Map<String, dynamic> dayScheduleFor(
    Map<String, dynamic> driver,
    String dayOfWeek,
  ) {
    final days = driver['days_summary'];
    if (days is List) {
      for (final item in days) {
        if (item is Map && item['day_of_week']?.toString() == dayOfWeek) {
          final isAvail = item['is_available'] == true || item['is_available'] == 1;
          final start = _hhmm(
            item['start_time'],
            _hhmm(driver['start_time'], '08:00'),
          );
          final end = _hhmm(
            item['end_time'],
            _hhmm(driver['end_time'], '22:00'),
          );
          final rawShift = (item['shift_key'] ?? '').toString().trim();
          final shiftKey = canonicalShiftOrder.contains(rawShift)
              ? rawShift
              : classifyShift(start, end);
          return {
            'day_of_week': dayOfWeek,
            'is_available': isAvail,
            'start_time': start,
            'end_time': end,
            'shift_key': shiftKey,
            'slot_minutes':
                (item['slot_minutes'] as num?)?.toInt() ??
                (driver['slot_minutes'] as num?)?.toInt() ??
                60,
            'slot_capacity':
                (item['slot_capacity'] as num?)?.toInt() ??
                (driver['slot_capacity'] as num?)?.toInt() ??
                2,
            'max_daily_orders':
                (item['max_daily_orders'] as num?)?.toInt() ??
                (driver['max_daily_orders'] as num?)?.toInt() ??
                20,
          };
        }
      }
    }

    // Legacy fallback if days_summary is omitted
    final todayDow = (driver['today_day_of_week'] ?? '').toString();
    final isToday = todayDow == dayOfWeek && todayDow.isNotEmpty;
    final start = _hhmm(
      isToday ? driver['today_start_time'] : driver['start_time'],
      _hhmm(driver['start_time'], '08:00'),
    );
    final end = _hhmm(
      isToday ? driver['today_end_time'] : driver['end_time'],
      _hhmm(driver['end_time'], '22:00'),
    );
    final isAvail = isToday
        ? driver['today_is_available'] != false
        : true;
    return {
      'day_of_week': dayOfWeek,
      'is_available': isAvail,
      'start_time': start,
      'end_time': end,
      'shift_key': classifyShift(start, end),
      'slot_minutes': (driver['slot_minutes'] as num?)?.toInt() ?? 60,
      'slot_capacity': (driver['slot_capacity'] as num?)?.toInt() ?? 2,
      'max_daily_orders': (driver['max_daily_orders'] as num?)?.toInt() ?? 20,
    };
  }

  static bool isWorkingOnDay(Map<String, dynamic> driver, String dayOfWeek) {
    return dayScheduleFor(driver, dayOfWeek)['is_available'] == true;
  }

  static String shiftForDay(Map<String, dynamic> driver, String dayOfWeek) {
    return (dayScheduleFor(driver, dayOfWeek)['shift_key'] ?? shiftCustom)
        .toString();
  }

  static int countWorkingOnDay(
    List<Map<String, dynamic>> drivers, {
    required String dayOfWeek,
    String roleFilter = roleAll,
  }) {
    return drivers
        .where(
          (d) =>
              matchesRoleFilter(d, roleFilter) &&
              isWorkingOnDay(d, dayOfWeek),
        )
        .length;
  }

  /// Dynamically collects only the shifts that actually have scheduled staff
  /// for [dayOfWeek] + [roleFilter], prefixed by `'all'`.
  static List<ShiftTabInfo> dynamicShiftsForDay(
    List<Map<String, dynamic>> drivers, {
    required String dayOfWeek,
    String roleFilter = roleAll,
  }) {
    final counts = <String, int>{};
    final sampleBounds = <String, (String, String)>{};
    var total = 0;

    for (final d in drivers) {
      if (!matchesRoleFilter(d, roleFilter)) continue;
      final dayInfo = dayScheduleFor(d, dayOfWeek);
      if (dayInfo['is_available'] != true) continue;

      total++;
      final shiftKey = (dayInfo['shift_key'] ?? shiftCustom).toString();
      counts[shiftKey] = (counts[shiftKey] ?? 0) + 1;
      sampleBounds.putIfAbsent(
        shiftKey,
        () => (
          (dayInfo['start_time'] ?? '').toString(),
          (dayInfo['end_time'] ?? '').toString(),
        ),
      );
    }

    final tabs = <ShiftTabInfo>[
      ShiftTabInfo(key: shiftAll, count: total),
    ];

    for (final key in canonicalShiftOrder) {
      final count = counts[key] ?? 0;
      if (count <= 0) continue;
      final bounds = shiftPresetBounds(key) ?? sampleBounds[key];
      tabs.add(
        ShiftTabInfo(
          key: key,
          count: count,
          startTime: bounds?.$1,
          endTime: bounds?.$2,
        ),
      );
    }

    return tabs;
  }

  static bool matchesSearch(Map<String, dynamic> driver, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;

    final name = (driver['name'] ?? '').toString().toLowerCase();
    final phone = (driver['phone'] ?? '').toString().toLowerCase();
    final city = (driver['city'] ?? '').toString().toLowerCase();
    final workCity = (driver['work_city'] ?? '').toString().toLowerCase();
    final neighborhood = (driver['neighborhood'] ?? '').toString().toLowerCase();
    final areas = (driver['service_areas'] ?? '').toString().toLowerCase();
    final upcomingOrders = (driver['upcoming_orders'] as List? ?? [])
        .whereType<Map>()
        .map((o) => '${o['patient_name'] ?? ''} ${o['patient_phone'] ?? ''}')
        .join(' ')
        .toLowerCase();

    return name.contains(q) ||
        phone.contains(q) ||
        city.contains(q) ||
        workCity.contains(q) ||
        neighborhood.contains(q) ||
        areas.contains(q) ||
        upcomingOrders.contains(q);
  }

  static bool isOnline(Map<String, dynamic> d) {
    if (d['is_online'] == true) return true;
    final duty = (d['duty_status'] ?? '').toString().toLowerCase();
    return duty == 'available' || duty == 'busy';
  }

  static bool hasPendingLeave(Map<String, dynamic> d) {
    if (d['has_pending_leave'] == true) return true;
    final leaves = d['leave_requests'];
    if (leaves is List) {
      return leaves.any(
        (item) =>
            item is Map &&
            item['status']?.toString().toLowerCase() == 'pending',
      );
    }
    return false;
  }

  static bool isOnLeaveToday(Map<String, dynamic> d) {
    return d['is_on_leave_today'] == true ||
        d['attendance_status']?.toString() == 'on_leave';
  }

  static bool isOnLeaveOrPending(Map<String, dynamic> d) {
    if (isOnLeaveToday(d) || hasPendingLeave(d)) return true;
    final att = d['attendance_status']?.toString();
    return att == 'on_leave' || att == 'pending_leave';
  }

  static bool isAbsent(Map<String, dynamic> d) {
    if (d['is_absent'] == true || d['attendance_status']?.toString() == 'absent') {
      return true;
    }
    if (d['is_absent'] == false) return false;
    return d['is_on_shift_now'] == true &&
        !isOnline(d) &&
        !isOnLeaveOrPending(d);
  }

  static bool matchesAttendanceFilter(
    Map<String, dynamic> d,
    String attendanceFilter,
  ) {
    return switch (attendanceFilter) {
      attendanceOnline => isOnline(d),
      attendanceOnShift => d['is_on_shift_now'] == true,
      attendanceLeave => isOnLeaveOrPending(d),
      attendanceAbsent => isAbsent(d),
      _ => true,
    };
  }

  static int countForAttendance(
    List<Map<String, dynamic>> drivers,
    String attendanceFilter, {
    String roleFilter = roleAll,
  }) {
    return drivers
        .where(
          (d) =>
              matchesRoleFilter(d, roleFilter) &&
              matchesAttendanceFilter(d, attendanceFilter),
        )
        .length;
  }

  static String attendanceTranslationKey(String attendanceFilter) {
    return switch (attendanceFilter) {
      attendanceOnline => 'admin_staff_schedule_att_online',
      attendanceOnShift => 'admin_staff_schedule_att_on_shift',
      attendanceLeave => 'admin_staff_schedule_att_leave',
      attendanceAbsent => 'admin_staff_schedule_att_absent',
      _ => 'admin_staff_schedule_att_all',
    };
  }

  static List<Map<String, dynamic>> filterDrivers(
    List<Map<String, dynamic>> drivers, {
    required String roleFilter,
    required String selectedDay,
    required String selectedShift,
    String attendanceFilter = attendanceAll,
    String query = '',
    bool includeOffDuty = false,
  }) {
    final matches = drivers.where((d) {
      if (!matchesRoleFilter(d, roleFilter)) return false;
      if (!matchesAttendanceFilter(d, attendanceFilter)) return false;

      final dayInfo = dayScheduleFor(d, selectedDay);
      final isWorking = dayInfo['is_available'] == true;
      final bypassDayOff =
          includeOffDuty || attendanceFilter != attendanceAll;
      if (!bypassDayOff && !isWorking) return false;

      if (!includeOffDuty && selectedShift != shiftAll) {
        final shiftKey = (dayInfo['shift_key'] ?? shiftCustom).toString();
        if (shiftKey != selectedShift) return false;
      }

      return matchesSearch(d, query);
    }).toList();

    matches.sort((a, b) {
      if (attendanceFilter == attendanceLeave) {
        final aPending = hasPendingLeave(a) ? 0 : 1;
        final bPending = hasPendingLeave(b) ? 0 : 1;
        if (aPending != bPending) return aPending.compareTo(bPending);
      }

      final aWorking = isWorkingOnDay(a, selectedDay) ? 0 : 1;
      final bWorking = isWorkingOnDay(b, selectedDay) ? 0 : 1;
      if (aWorking != bWorking) return aWorking.compareTo(bWorking);

      final aOnline = isOnline(a) ? 0 : 1;
      final bOnline = isOnline(b) ? 0 : 1;
      if (aOnline != bOnline) return aOnline.compareTo(bOnline);

      return (a['name'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['name'] ?? '').toString().toLowerCase());
    });

    return matches;
  }

  /// Orders `_week` rows in Saturday -> Friday order while preserving all entries.
  static List<Map<String, dynamic>> orderWeekRows(
    List<Map<String, dynamic>> weekRows,
  ) {
    final byDay = <String, Map<String, dynamic>>{};
    final extras = <Map<String, dynamic>>[];
    for (final r in weekRows) {
      final day = (r['day_of_week'] ?? '').toString();
      if (day.isNotEmpty && saturdayToFridayDays.contains(day)) {
        byDay[day] = r;
      } else {
        extras.add(r);
      }
    }
    return [
      for (final day in saturdayToFridayDays)
        if (byDay.containsKey(day)) byDay[day]!,
      ...extras,
    ];
  }
}
