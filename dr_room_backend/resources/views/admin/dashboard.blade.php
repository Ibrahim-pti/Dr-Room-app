@php
    $loc = in_array($locale ?? app()->getLocale(), ['ckb', 'kmr', 'ar', 'en'], true) ? ($locale ?? app()->getLocale()) : 'ckb';
    $isRtl = in_array($loc, ['ckb', 'kmr', 'ar'], true);
    $tr = [
        'ckb' => [
            'brand_badge' => 'داشبۆردی بەڕێوەبەران',
            'main_site' => 'ماڵپەڕی سەرەکی',
            'logout' => 'چوونەدەرەوە',
            'print' => 'چاپ / PDF',
            'refresh' => 'نوێکردنەوە',
            'overview' => 'سەرەکی',
            'orders' => 'داواکارییەکان',
            'nurses' => 'ناوەندە تەندروستییەکان',
            'labs' => 'تاقیگەکان',
            'drivers' => 'ستافی گەڕۆک',
            'patients' => 'نەخۆشەکان',
            'analytics' => 'ئامار و حیساباتی گشتی',
            'banners' => 'بانەر و ڕیکلامەکان',
            'notifications' => 'ئاگادارکردنەوەکان',
            'tickets' => 'سکاڵا و پشتیوانی',
            'coupons' => 'کۆدەکانی داشکاندن',
            'finance' => 'دارایی و خەرجی',
            'system' => 'ستاف و ڕێکخستن',
            'account' => 'هەژمار و وشەی تێپەڕ',
            'full_name' => 'ناوی تەواو',
            'phone' => 'ژمارەی مۆبایل',
            'email' => 'ئیمەیڵ',
            'cur_pass' => 'وشەی تێپەڕی ئێستا',
            'new_pass' => 'وشەی تێپەڕی نوێ',
            'conf_pass' => 'دووبارەکردنەوەی وشەی تێپەڕی نوێ',
            'pending_alert' => 'داواکاری چاوەڕوانکراو هەیە بۆ پەسەندکردن',
            'approve' => 'پەسەندکردن',
            'reject' => 'ڕەتکردنەوە',
            'delete' => 'سڕینەوە',
            'archive' => 'ئەرشیفکردن',
            'restore' => 'چالاککردنەوە',
            'active_tab' => 'چالاکەکان',
            'archive_tab' => 'ئەرشیفی کۆن',
            'send_new' => 'ناردنی نوێ',
            'add_new' => '+ زیادکردن',
            'search' => 'گەڕان...',
            'status' => 'دۆخ',
            'actions' => 'کردارەکان',
            'date' => 'بەروار',
            'save' => 'پاشەکەوتکردن',
            'all' => 'هەموو',
            'loading' => 'بارکردن...',
            'empty' => 'هیچ تۆمارێک نەدۆزرایەوە',
        ],
        'kmr' => [
            'brand_badge' => 'داشبۆردێ ڕێڤەبەران',
            'main_site' => 'مالپەرێ سەرەکی',
            'logout' => 'دەرکەفتن',
            'print' => 'چاپ / PDF',
            'refresh' => 'نووکرن',
            'overview' => 'سەرەکی',
            'orders' => 'داخوازی',
            'nurses' => 'ناڤەندێن تەندروستی',
            'labs' => 'تاقیگە',
            'drivers' => 'ستافێ گەڕۆک',
            'patients' => 'نەخۆش',
            'analytics' => 'ئامار و حیساباتێن گشتی',
            'banners' => 'ڕیکلام و بانەر',
            'notifications' => 'ئاگادارکرن',
            'tickets' => 'پشتیوانی و تیکێت',
            'coupons' => 'کۆدێن داشکاندنێ',
            'finance' => 'دارایی و خەرجی',
            'system' => 'ستاف و ڕێکخستن',
            'account' => 'هەژمار و پەیڤا نهێنی',
            'full_name' => 'ناڤێ تەمام',
            'phone' => 'ژمارا مۆبایلێ',
            'email' => 'ئیمەیڵ',
            'cur_pass' => 'پەیڤا نهێنی یا نها',
            'new_pass' => 'پەیڤا نهێنی یا نوو',
            'conf_pass' => 'دووپاتکرنا پەیڤا نهێنی یا نوو',
            'pending_alert' => 'داخوازیێن چاڤەڕێکری یێن هەین',
            'approve' => 'پەسەندکرن',
            'reject' => 'ڕەتکرن',
            'delete' => 'ژێبرن',
            'archive' => 'ئەرشیفکرن',
            'restore' => 'چالاککرنەڤە',
            'active_tab' => 'یێن چالاک',
            'archive_tab' => 'ئەرشیفێ کەڤن',
            'send_new' => 'هنارتنا نوو',
            'add_new' => '+ زێدەکرن',
            'search' => 'لێگەریان...',
            'status' => 'ڕەوش',
            'actions' => 'کریار',
            'date' => 'بەروار',
            'save' => 'تۆمارکرن',
            'all' => 'هەمی',
            'loading' => 'بارکرن...',
            'empty' => 'چ تۆمار نەهاتنە دیتن',
        ],
        'ar' => [
            'brand_badge' => 'لوحة الإدارة',
            'main_site' => 'الموقع الرئيسي',
            'logout' => 'تسجيل الخروج',
            'print' => 'طباعة / PDF',
            'refresh' => 'تحديث',
            'overview' => 'الرئيسية',
            'orders' => 'الطلبات',
            'nurses' => 'المراكز الصحية',
            'labs' => 'المختبرات',
            'drivers' => 'الكادر الجوال',
            'patients' => 'المرضى',
            'analytics' => 'التقارير والحساب العام',
            'banners' => 'الإعلانات والبنرات',
            'notifications' => 'الإشعارات',
            'tickets' => 'الدعم والتذاكر',
            'coupons' => 'أكواد الخصم',
            'finance' => 'المالية والمصاريف',
            'system' => 'الكادر والإعدادات',
            'account' => 'الحساب وكلمة المرور',
            'full_name' => 'الاسم الكامل',
            'phone' => 'رقم الهاتف',
            'email' => 'البريد الإلكتروني',
            'cur_pass' => 'كلمة المرور الحالية',
            'new_pass' => 'كلمة المرور الجديدة',
            'conf_pass' => 'تأكيد كلمة المرور الجديدة',
            'pending_alert' => 'توجد طلبات بانتظار المراجعة والاعتماد',
            'approve' => 'اعتماد',
            'reject' => 'رفض',
            'delete' => 'حذف',
            'archive' => 'أرشفة',
            'restore' => 'استعادة',
            'active_tab' => 'النشطة',
            'archive_tab' => 'الأرشيف القديم',
            'send_new' => 'إرسال جديد',
            'add_new' => '+ إضافة',
            'search' => 'بحث...',
            'status' => 'الحالة',
            'actions' => 'الإجراءات',
            'date' => 'التاريخ',
            'save' => 'حفظ',
            'all' => 'الكل',
            'loading' => 'جاري التحميل...',
            'empty' => 'لا توجد سجلات',
        ],
        'en' => [
            'brand_badge' => 'Management Dashboard',
            'main_site' => 'Main Site',
            'logout' => 'Sign Out',
            'print' => 'Print / PDF',
            'refresh' => 'Refresh',
            'overview' => 'Overview',
            'orders' => 'Orders',
            'nurses' => 'Health Centers',
            'labs' => 'Laboratories',
            'drivers' => 'Mobile Medical Staff',
            'patients' => 'Patients',
            'analytics' => 'Analytics & Accounting',
            'banners' => 'Ads & Banners',
            'notifications' => 'Notifications',
            'tickets' => 'Support Tickets',
            'coupons' => 'Promo Coupons',
            'finance' => 'Finance & Expenses',
            'system' => 'Staff & System',
            'account' => 'Account & Password',
            'full_name' => 'Full Name',
            'phone' => 'Mobile Number',
            'email' => 'Email Address',
            'cur_pass' => 'Current Password',
            'new_pass' => 'New Password',
            'conf_pass' => 'Confirm New Password',
            'pending_alert' => 'Pending items awaiting review and approval',
            'approve' => 'Approve',
            'reject' => 'Reject',
            'delete' => 'Delete',
            'archive' => 'Archive',
            'restore' => 'Restore',
            'active_tab' => 'Active',
            'archive_tab' => 'Old Archive',
            'send_new' => 'Send New',
            'add_new' => '+ Add New',
            'search' => 'Search...',
            'status' => 'Status',
            'actions' => 'Actions',
            'date' => 'Date',
            'save' => 'Save',
            'all' => 'All',
            'loading' => 'Loading...',
            'empty' => 'No records found',
        ],
    ][$loc];
@endphp
<!DOCTYPE html>
<html lang="{{ $loc }}" dir="{{ $isRtl ? 'rtl' : 'ltr' }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>DrRoom — {{ $tr['brand_badge'] }}</title>
    <link rel="icon" type="image/x-icon" href="{{ asset('favicon.ico') }}">
    <link rel="icon" type="image/png" sizes="32x32" href="{{ asset('favicon.png') }}">
    <script src="https://cdn.tailwindcss.com"></script>
    <script defer src="https://cdn.jsdelivr.net/npm/alpinejs@3.13.3/dist/cdn.min.js"></script>
    <link rel="stylesheet" href="/css/kurdish-font.css">
    <link href="https://fonts.googleapis.com/css2?family=Noto+Kufi+Arabic:wght@400;500;600;700;800;900&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
    <style>
        body {
            font-family: {{ $isRtl ? "'Rabar', 'Noto Kufi Arabic', sans-serif" : "'Plus Jakarta Sans', sans-serif" }};
        }
        [x-cloak] { display: none !important; }
        @media print {
            .no-print { display: none !important; }
            body { background: #fff !important; }
        }
    </style>
</head>
<body class="bg-slate-50 text-slate-900 min-h-screen" x-data="adminPanel()" x-init="init()">

    <!-- Mobile Sidebar Overlay -->
    <div x-show="sidebarOpen" x-cloak @click="sidebarOpen = false" class="fixed inset-0 bg-slate-900/40 z-40 lg:hidden no-print"></div>

    <div class="flex min-h-screen">
        <!-- Sidebar (Flat Zero-Shadow Design) -->
        <aside :class="sidebarOpen ? 'translate-x-0' : ({{ $isRtl ? "'translate-x-full'" : "'-translate-x-full'" }} + ' lg:translate-x-0')"
               class="fixed lg:sticky top-0 {{ $isRtl ? 'right-0 border-l' : 'left-0 border-r' }} z-50 h-screen w-72 bg-white border-slate-200 flex flex-col transition-transform duration-200 no-print">
            <!-- Brand -->
            <div class="p-5 border-b border-slate-100 flex items-center justify-between gap-2">
                <a href="/{{ $loc }}" class="flex items-center gap-3">
                    <img src="{{ asset('images/logo.png') }}" alt="DrRoom" class="w-10 h-10 rounded-xl border border-slate-200 object-cover">
                    <div>
                        <div class="font-black text-base text-slate-900 leading-none" style="direction:ltr">Dr<span class="text-blue-600">Room</span></div>
                        <span class="inline-block mt-1 text-[10px] font-extrabold text-indigo-700 bg-indigo-50 px-2 py-0.5 rounded-md border border-indigo-200">{{ $tr['brand_badge'] }}</span>
                    </div>
                </a>
                <button @click="sidebarOpen = false" class="lg:hidden p-1.5 rounded-lg border border-slate-200 text-slate-500">✕</button>
            </div>

            <!-- Admin Info -->
            <div class="px-5 py-3.5 border-b border-slate-100 bg-slate-50/70">
                <div class="text-xs font-black text-slate-800 truncate">{{ $adminUser->name }}</div>
                <div class="text-[11px] font-bold text-blue-600 mt-0.5">{{ $roleLabel }}</div>
            </div>

            <!-- Nav Items -->
            <nav class="flex-1 overflow-y-auto p-3 space-y-1 text-xs font-bold">
                <template x-for="item in visibleNav()" :key="item.id">
                    <button @click="switchSection(item.id)"
                            :class="tab === item.id ? 'bg-blue-600 text-white border-blue-600' : 'text-slate-700 hover:bg-slate-100 border-transparent'"
                            class="w-full flex items-center justify-between gap-2.5 px-3.5 py-2.5 rounded-xl border transition cursor-pointer text-start">
                        <span class="flex items-center gap-2.5 truncate">
                            <span x-text="item.icon" class="text-sm"></span>
                            <span x-text="item.label" class="truncate"></span>
                        </span>
                        <span x-show="item.badge && item.badge > 0"
                              :class="tab === item.id ? 'bg-white/20 text-white' : 'bg-red-500 text-white'"
                              class="px-2 py-0.5 rounded-full text-[10px] font-black"
                              x-text="item.badge"></span>
                    </button>
                </template>
            </nav>

            <!-- Bottom Actions -->
            <div class="p-3 border-t border-slate-100 space-y-2">
                <a href="/{{ $loc }}" class="w-full flex items-center justify-center gap-2 py-2.5 rounded-xl border border-slate-200 bg-slate-50 hover:bg-slate-100 text-slate-700 text-xs font-bold transition">
                    <span>🏠</span>
                    <span>{{ $tr['main_site'] }}</span>
                </a>
                <form method="POST" action="{{ route('admin.logout') }}">
                    @csrf
                    <button type="submit" class="w-full flex items-center justify-center gap-2 py-2.5 rounded-xl border border-red-200 bg-red-50 hover:bg-red-100 text-red-700 text-xs font-bold transition cursor-pointer">
                        <span>🚪</span>
                        <span>{{ $tr['logout'] }}</span>
                    </button>
                </form>
            </div>
        </aside>

        <!-- Main Workspace -->
        <div class="flex-1 min-w-0 flex flex-col">
            <!-- Header Bar -->
            <header class="sticky top-0 z-30 bg-white border-b border-slate-200 px-4 sm:px-6 py-3.5 flex flex-wrap items-center justify-between gap-3 no-print">
                <div class="flex items-center gap-3">
                    <button @click="sidebarOpen = true" class="lg:hidden p-2 rounded-xl border border-slate-200 bg-slate-50 text-slate-700">☰</button>
                    <div>
                        <h1 class="text-base sm:text-lg font-black text-slate-900" x-text="currentTitle()"></h1>
                        <div class="text-[11px] text-slate-500 font-semibold">{{ $tr['brand_badge'] }}</div>
                    </div>
                </div>

                <div class="flex flex-wrap items-center gap-2">
                    <div class="flex items-center gap-1 bg-slate-100 p-1 rounded-xl border border-slate-200">
                        @foreach(['ckb' => 'سۆرانی', 'kmr' => 'بادینی', 'ar' => 'ع', 'en' => 'EN'] as $code => $lbl)
                            <a href="?lang={{ $code }}" class="px-2 py-1 rounded-lg text-[11px] font-bold transition {{ $loc === $code ? 'bg-blue-600 text-white' : 'text-slate-600 hover:bg-white' }}">{{ $lbl }}</a>
                        @endforeach
                    </div>

                    <button @click="window.print()" class="px-3 py-2 rounded-xl border border-slate-200 bg-slate-50 hover:bg-slate-100 text-slate-700 text-xs font-bold cursor-pointer">
                        🖨️ {{ $tr['print'] }}
                    </button>

                    <button @click="refreshActive()" class="px-3 py-2 rounded-xl border border-blue-600 bg-blue-600 hover:bg-blue-700 text-white text-xs font-bold cursor-pointer">
                        ↻ {{ $tr['refresh'] }}
                    </button>
                </div>
            </header>

            <!-- Toast Alert -->
            <div x-show="toast.show" x-cloak class="mx-4 sm:mx-6 mt-4 p-3.5 rounded-2xl border text-xs font-bold flex items-center justify-between no-print"
                 :class="toast.error ? 'bg-red-50 border-red-200 text-red-700' : 'bg-emerald-50 border-emerald-200 text-emerald-700'">
                <span x-text="toast.message"></span>
                <button @click="toast.show = false" class="px-2 cursor-pointer">✕</button>
            </div>

            <!-- Content Area -->
            <main class="p-4 sm:p-6 flex-1 space-y-6">
                <!-- 1. OVERVIEW -->
                <section x-show="tab === 'overview'" x-cloak class="space-y-6">
                    <!-- Pending Alert -->
                    <div x-show="totalPending() > 0" class="p-4 rounded-2xl bg-amber-50 border border-amber-200 flex flex-wrap items-center justify-between gap-3">
                        <div class="flex items-center gap-3">
                            <span class="w-9 h-9 rounded-full bg-amber-200/70 text-amber-800 flex items-center justify-center font-black">!</span>
                            <div>
                                <div class="text-sm font-black text-amber-900" x-text="totalPending() + ' ' + @js($tr['pending_alert'])"></div>
                            </div>
                        </div>
                        <button @click="openFirstPending()" class="px-3.5 py-2 rounded-xl bg-amber-600 hover:bg-amber-700 text-white text-xs font-bold cursor-pointer">
                            {{ $tr['orders'] }}
                        </button>
                    </div>

                    <!-- KPI Grid -->
                    <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
                        <template x-for="card in overviewCards()" :key="card.id">
                            <div @click="switchSection(card.tab)" class="bg-white rounded-2xl border border-slate-200 hover:border-blue-400 p-4 transition cursor-pointer">
                                <div class="flex items-center justify-between mb-3">
                                    <span class="w-10 h-10 rounded-xl flex items-center justify-center text-lg" :class="card.bg" x-text="card.icon"></span>
                                    <span x-show="card.pending > 0" class="px-2.5 py-0.5 rounded-full bg-red-500 text-white text-[11px] font-black" x-text="card.pending"></span>
                                </div>
                                <div class="text-2xl font-black text-slate-900" x-text="card.count"></div>
                                <div class="text-xs font-bold text-slate-600 mt-1" x-text="card.label"></div>
                            </div>
                        </template>
                    </div>

                    <!-- Recent Orders Table -->
                    <div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
                        <div class="px-5 py-4 border-b border-slate-100 flex items-center justify-between">
                            <h2 class="text-sm font-black text-slate-900">{{ $tr['orders'] }}</h2>
                            <button @click="switchSection('orders')" class="text-xs font-bold text-blue-600 cursor-pointer">{{ $tr['all'] }} →</button>
                        </div>
                        <div class="overflow-x-auto">
                            <table class="w-full text-xs">
                                <thead class="bg-slate-50 text-slate-600 border-b border-slate-200">
                                    <tr>
                                        <th class="p-3 text-start">#</th>
                                        <th class="p-3 text-start">{{ $tr['patients'] }}</th>
                                        <th class="p-3 text-start">{{ $tr['status'] }}</th>
                                        <th class="p-3 text-start">IQD</th>
                                        <th class="p-3 text-start">{{ $tr['date'] }}</th>
                                    </tr>
                                </thead>
                                <tbody class="divide-y divide-slate-100">
                                    <template x-for="o in (stats.recent_orders || [])" :key="o.id">
                                        <tr>
                                            <td class="p-3 font-black" x-text="'#' + o.id"></td>
                                            <td class="p-3 font-bold" x-text="o.patient?.name || '-'"></td>
                                            <td class="p-3"><span class="px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 font-bold" x-text="o.status"></span></td>
                                            <td class="p-3 font-black text-emerald-700" x-text="formatMoney(o.total_price)"></td>
                                            <td class="p-3 text-slate-500" x-text="formatDate(o.created_at)"></td>
                                        </tr>
                                    </template>
                                </tbody>
                            </table>
                        </div>
                    </div>
                </section>

                <!-- 2. ORDERS -->
                <section x-show="tab === 'orders'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-4 flex flex-wrap items-center gap-3 no-print">
                        <input x-model="filters.ordersQuery" type="text" placeholder="{{ $tr['search'] }}" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold outline-none focus:border-blue-500">
                        <select x-model="filters.ordersStatus" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-bold outline-none">
                            <option value="all">{{ $tr['all'] }}</option>
                            <option value="pending">pending</option>
                            <option value="accepted">accepted</option>
                            <option value="processing">processing</option>
                            <option value="completed">completed</option>
                            <option value="cancelled">cancelled</option>
                        </select>
                        <input x-model="filters.ordersDate" type="date" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold outline-none">
                        <button x-show="filters.ordersDate || filters.ordersQuery || filters.ordersStatus !== 'all'" @click="filters.ordersDate=''; filters.ordersQuery=''; filters.ordersStatus='all'" class="px-3 py-2 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">✕</button>
                    </div>

                    <div class="space-y-3">
                        <template x-for="o in filteredOrders()" :key="o.id">
                            <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
                                <div class="flex flex-wrap items-center justify-between gap-2">
                                    <div class="flex items-center gap-2">
                                        <span class="px-2.5 py-1 rounded-lg bg-blue-50 text-blue-700 text-xs font-black" x-text="'#' + o.id"></span>
                                        <span class="text-xs font-bold text-slate-500" x-text="o.service_type"></span>
                                        <span class="px-2.5 py-0.5 rounded-full bg-slate-100 text-slate-700 text-[11px] font-bold" x-text="o.status"></span>
                                    </div>
                                    <div class="flex items-center gap-3 text-xs">
                                        <span class="font-bold text-slate-500" x-text="formatDateWithDay(o.created_at)"></span>
                                        <span class="font-black text-emerald-700" x-text="formatMoney(o.total_price) + ' IQD'"></span>
                                    </div>
                                </div>
                                <div class="grid sm:grid-cols-3 gap-2 text-xs text-slate-600">
                                    <div><strong class="text-slate-800">{{ $tr['patients'] }}:</strong> <span x-text="o.patient?.name || '-'"></span> (<span x-text="o.patient?.phone || '-'"></span>)</div>
                                    <div><strong class="text-slate-800">{{ $tr['nurses'] }}:</strong> <span x-text="o.assigned_nurse?.name || '-'"></span></div>
                                    <div><strong class="text-slate-800">{{ $tr['drivers'] }}:</strong> <span x-text="o.assigned_driver?.name || '-'"></span></div>
                                </div>
                                <div class="flex flex-wrap items-center gap-2 pt-2 border-t border-slate-100 no-print">
                                    <select @change="updateOrderStatus(o.id, $event.target.value)" :value="o.status" class="h-9 px-2.5 rounded-xl bg-slate-50 border border-slate-200 text-xs font-bold">
                                        <option value="pending">pending</option>
                                        <option value="accepted">accepted</option>
                                        <option value="processing">processing</option>
                                        <option value="completed">completed</option>
                                        <option value="cancelled">cancelled</option>
                                    </select>
                                    <button @click="replyOrderPrompt(o)" class="px-3 py-1.5 rounded-xl bg-teal-50 text-teal-700 border border-teal-200 text-xs font-bold cursor-pointer">💬 Staff Reply</button>
                                    <button @click="deleteOrder(o.id)" class="px-3 py-1.5 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">{{ $tr['delete'] }}</button>
                                </div>
                            </div>
                        </template>
                        <div x-show="filteredOrders().length === 0" class="bg-white rounded-2xl border border-slate-200 p-8 text-center text-xs font-bold text-slate-500">{{ $tr['empty'] }}</div>
                    </div>
                </section>

                <!-- 3. HEALTH CENTERS (NURSES / CLINICS / HOSPITALS) -->
                <section x-show="tab === 'nurses'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-4 flex flex-wrap items-center justify-between gap-3 no-print">
                        <input x-model="filters.nursesQuery" type="text" placeholder="{{ $tr['search'] }}" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold outline-none">
                        <button @click="addNursePrompt()" class="px-4 py-2 rounded-xl bg-blue-600 text-white text-xs font-bold cursor-pointer">{{ $tr['add_new'] }}</button>
                    </div>
                    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
                        <template x-for="u in filteredList(lists.nurses, filters.nursesQuery)" :key="u.id">
                            <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
                                <div class="flex items-start justify-between gap-2">
                                    <div>
                                        <div class="text-sm font-black text-slate-900" x-text="u.name"></div>
                                        <div class="text-xs text-slate-500 font-semibold" x-text="u.phone"></div>
                                    </div>
                                    <span class="px-2.5 py-0.5 rounded-full text-[11px] font-bold"
                                          :class="u.status === 'approved' ? 'bg-emerald-50 text-emerald-700 border border-emerald-200' : 'bg-amber-50 text-amber-700 border border-amber-200'"
                                          x-text="u.status"></span>
                                </div>
                                <div class="text-xs text-slate-600">
                                    <span class="px-2 py-0.5 rounded-md bg-sky-50 text-sky-700 border border-sky-200 font-bold" x-text="u.nurse?.service_type || 'home_nursing'"></span>
                                    <span class="mx-1">·</span>
                                    <span x-text="u.nurse?.city || '-'"></span>
                                </div>
                                <div class="flex flex-wrap gap-2 pt-2 border-t border-slate-100 no-print">
                                    <button x-show="u.status !== 'approved'" @click="providerAction('nurses', u.id, 'approve')" class="px-3 py-1.5 rounded-xl bg-emerald-600 text-white text-xs font-bold cursor-pointer">{{ $tr['approve'] }}</button>
                                    <button x-show="u.status === 'pending'" @click="providerAction('nurses', u.id, 'reject')" class="px-3 py-1.5 rounded-xl bg-amber-50 text-amber-700 border border-amber-200 text-xs font-bold cursor-pointer">{{ $tr['reject'] }}</button>
                                    <button @click="providerDelete('nurses', u.id)" class="px-3 py-1.5 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">{{ $tr['delete'] }}</button>
                                </div>
                            </div>
                        </template>
                    </div>
                </section>

                <!-- 4. LABS -->
                <section x-show="tab === 'labs'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-4 flex flex-wrap items-center justify-between gap-3 no-print">
                        <input x-model="filters.labsQuery" type="text" placeholder="{{ $tr['search'] }}" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold outline-none">
                        <button @click="addLabPrompt()" class="px-4 py-2 rounded-xl bg-blue-600 text-white text-xs font-bold cursor-pointer">{{ $tr['add_new'] }}</button>
                    </div>
                    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
                        <template x-for="u in filteredList(lists.labs, filters.labsQuery)" :key="u.id">
                            <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
                                <div class="flex items-start justify-between gap-2">
                                    <div>
                                        <div class="text-sm font-black text-slate-900" x-text="u.name"></div>
                                        <div class="text-xs text-slate-500 font-semibold" x-text="u.phone"></div>
                                    </div>
                                    <span class="px-2.5 py-0.5 rounded-full text-[11px] font-bold"
                                          :class="u.status === 'approved' ? 'bg-emerald-50 text-emerald-700 border border-emerald-200' : 'bg-amber-50 text-amber-700 border border-amber-200'"
                                          x-text="u.status"></span>
                                </div>
                                <div class="text-xs text-slate-600" x-text="u.lab?.address || u.lab?.city || '-'"></div>
                                <div class="flex flex-wrap gap-2 pt-2 border-t border-slate-100 no-print">
                                    <button x-show="u.status !== 'approved'" @click="providerAction('labs', u.id, 'approve')" class="px-3 py-1.5 rounded-xl bg-emerald-600 text-white text-xs font-bold cursor-pointer">{{ $tr['approve'] }}</button>
                                    <button x-show="u.status === 'pending'" @click="providerAction('labs', u.id, 'reject')" class="px-3 py-1.5 rounded-xl bg-amber-50 text-amber-700 border border-amber-200 text-xs font-bold cursor-pointer">{{ $tr['reject'] }}</button>
                                    <button @click="providerDelete('labs', u.id)" class="px-3 py-1.5 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">{{ $tr['delete'] }}</button>
                                </div>
                            </div>
                        </template>
                    </div>
                </section>

                <!-- 5. MOBILE MEDICAL STAFF (DRIVERS) -->
                <section x-show="tab === 'drivers'" x-cloak class="space-y-4">
                    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
                        <template x-for="u in lists.drivers" :key="u.id">
                            <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
                                <div class="flex items-start justify-between gap-2">
                                    <div>
                                        <div class="text-sm font-black text-slate-900" x-text="u.name"></div>
                                        <div class="text-xs text-slate-500 font-semibold" x-text="u.phone"></div>
                                    </div>
                                    <span class="px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-slate-100 text-slate-700" x-text="u.status"></span>
                                </div>
                                <div class="text-xs text-slate-600">
                                    <span x-text="u.driver?.city || '-'"></span> ·
                                    <span x-text="u.driver?.duty_status || 'offline'"></span>
                                </div>
                                <div class="flex flex-wrap gap-2 pt-2 border-t border-slate-100 no-print">
                                    <button x-show="u.status !== 'approved'" @click="providerAction('drivers', u.id, 'approve')" class="px-3 py-1.5 rounded-xl bg-emerald-600 text-white text-xs font-bold cursor-pointer">{{ $tr['approve'] }}</button>
                                    <button @click="providerAction('drivers', u.id, 'toggle-block')" class="px-3 py-1.5 rounded-xl bg-amber-50 text-amber-700 border border-amber-200 text-xs font-bold cursor-pointer">Block/Unblock</button>
                                </div>
                            </div>
                        </template>
                    </div>
                </section>

                <!-- 6. PATIENTS -->
                <section x-show="tab === 'patients'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-4 no-print">
                        <input x-model="filters.patientsQuery" type="text" placeholder="{{ $tr['search'] }}" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold outline-none w-full sm:w-80">
                    </div>
                    <div class="bg-white rounded-2xl border border-slate-200 overflow-x-auto">
                        <table class="w-full text-xs">
                            <thead class="bg-slate-50 border-b border-slate-200 text-slate-600">
                                <tr>
                                    <th class="p-3 text-start">#</th>
                                    <th class="p-3 text-start">{{ $tr['patients'] }}</th>
                                    <th class="p-3 text-start">Phone</th>
                                    <th class="p-3 text-start">{{ $tr['orders'] }}</th>
                                    <th class="p-3 text-start">IQD</th>
                                    <th class="p-3 text-start">{{ $tr['status'] }}</th>
                                    <th class="p-3 text-start no-print">{{ $tr['actions'] }}</th>
                                </tr>
                            </thead>
                            <tbody class="divide-y divide-slate-100">
                                <template x-for="p in filteredList(lists.patients, filters.patientsQuery)" :key="p.id">
                                    <tr>
                                        <td class="p-3 font-black" x-text="p.id"></td>
                                        <td class="p-3 font-bold" x-text="p.name"></td>
                                        <td class="p-3" x-text="p.phone"></td>
                                        <td class="p-3 font-bold" x-text="p.orders_count"></td>
                                        <td class="p-3 font-bold text-emerald-700" x-text="formatMoney(p.total_spent)"></td>
                                        <td class="p-3"><span class="px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 font-bold" x-text="p.status"></span></td>
                                        <td class="p-3 no-print">
                                            <button @click="togglePatientBlock(p.id)" class="px-2.5 py-1 rounded-lg bg-amber-50 text-amber-700 border border-amber-200 font-bold cursor-pointer">Block/Unblock</button>
                                        </td>
                                    </tr>
                                </template>
                            </tbody>
                        </table>
                    </div>
                </section>

                <!-- 7. ANALYTICS & GENERAL ACCOUNTING -->
                <section x-show="tab === 'analytics'" x-cloak class="space-y-4">
                    <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
                        <div class="bg-white rounded-2xl border border-slate-200 p-4">
                            <div class="text-xs text-slate-500 font-bold">Total Revenue</div>
                            <div class="text-xl font-black text-slate-900 mt-1" x-text="formatMoney(analytics.summary?.total_revenue || 0) + ' IQD'"></div>
                        </div>
                        <div class="bg-white rounded-2xl border border-slate-200 p-4">
                            <div class="text-xs text-slate-500 font-bold">Banner Ads Revenue</div>
                            <div class="text-xl font-black text-blue-700 mt-1" x-text="formatMoney(analytics.summary?.banner_revenue || 0) + ' IQD'"></div>
                        </div>
                        <div class="bg-white rounded-2xl border border-slate-200 p-4">
                            <div class="text-xs text-slate-500 font-bold">Commission Revenue</div>
                            <div class="text-xl font-black text-emerald-700 mt-1" x-text="formatMoney(analytics.summary?.commission_revenue || 0) + ' IQD'"></div>
                        </div>
                        <div class="bg-white rounded-2xl border border-slate-200 p-4">
                            <div class="text-xs text-slate-500 font-bold">Net Profit</div>
                            <div class="text-xl font-black text-indigo-700 mt-1" x-text="formatMoney(analytics.summary?.net_profit || 0) + ' IQD'"></div>
                        </div>
                    </div>

                    <div class="bg-white rounded-2xl border border-slate-200 overflow-x-auto">
                        <table class="w-full text-xs">
                            <thead class="bg-slate-50 border-b border-slate-200 text-slate-600">
                                <tr>
                                    <th class="p-3 text-start">Month</th>
                                    <th class="p-3 text-start">{{ $tr['orders'] }}</th>
                                    <th class="p-3 text-start">Gross Revenue</th>
                                    <th class="p-3 text-start">Ad Revenue</th>
                                    <th class="p-3 text-start">Expenses</th>
                                    <th class="p-3 text-start">Net</th>
                                </tr>
                            </thead>
                            <tbody class="divide-y divide-slate-100">
                                <template x-for="m in (analytics.monthly_rows || [])" :key="m.month">
                                    <tr>
                                        <td class="p-3 font-black" x-text="m.month"></td>
                                        <td class="p-3 font-bold" x-text="m.orders_count"></td>
                                        <td class="p-3 font-bold" x-text="formatMoney(m.total_revenue)"></td>
                                        <td class="p-3 font-bold text-blue-700" x-text="formatMoney(m.banner_revenue || 0)"></td>
                                        <td class="p-3 font-bold text-red-700" x-text="formatMoney(m.expenses)"></td>
                                        <td class="p-3 font-black text-emerald-700" x-text="formatMoney(m.net_profit)"></td>
                                    </tr>
                                </template>
                            </tbody>
                        </table>
                    </div>
                </section>

                <!-- 8. BANNERS & ADS (WITH GENERAL ACCOUNTING & OLD ARCHIVE) -->
                <section x-show="tab === 'banners'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-3 no-print">
                        <h3 class="text-sm font-black text-slate-900">{{ $tr['add_new'] }} — {{ $tr['banners'] }}</h3>
                        <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-3 text-xs">
                            <input x-model="forms.banner.title" type="text" placeholder="Title" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <input x-model="forms.banner.advertiser_name" type="text" placeholder="Advertiser" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <input x-model="forms.banner.price" type="number" placeholder="Price (IQD)" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <input x-model="forms.banner.ad_date" type="date" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <input x-model="forms.banner.end_date" type="date" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <select x-model="forms.banner.payment_method" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-bold">
                                <option value="cash">Cash</option>
                                <option value="fastpay">FastPay</option>
                                <option value="fib">FIB</option>
                                <option value="zaincash">ZainCash</option>
                                <option value="card">Card</option>
                            </select>
                            <input type="file" @change="forms.banner.image = $event.target.files[0]" accept="image/*" class="h-10 px-3 py-2 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                        </div>
                        <button @click="submitBanner()" class="px-4 py-2 rounded-xl bg-blue-600 text-white text-xs font-bold cursor-pointer">{{ $tr['save'] }}</button>
                    </div>

                    <div class="flex gap-2 no-print">
                        <button @click="subTabs.banners='active'" :class="subTabs.banners==='active' ? 'bg-blue-600 text-white' : 'bg-white text-slate-700 border border-slate-200'" class="px-4 py-2 rounded-xl text-xs font-bold cursor-pointer">{{ $tr['active_tab'] }}</button>
                        <button @click="subTabs.banners='archived'" :class="subTabs.banners==='archived' ? 'bg-blue-600 text-white' : 'bg-white text-slate-700 border border-slate-200'" class="px-4 py-2 rounded-xl text-xs font-bold cursor-pointer">{{ $tr['archive_tab'] }}</button>
                    </div>

                    <div class="grid sm:grid-cols-2 gap-4">
                        <template x-for="b in filteredBanners()" :key="b.id">
                            <div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
                                <img x-show="b.image_url" :src="b.image_url" class="w-full h-36 object-cover bg-slate-100">
                                <div class="p-4 space-y-2">
                                    <div class="flex items-center justify-between">
                                        <span class="text-sm font-black text-slate-900" x-text="b.title || ('#' + b.id)"></span>
                                        <span class="text-xs font-black text-emerald-700" x-text="formatMoney(b.price) + ' IQD'"></span>
                                    </div>
                                    <div class="text-xs text-slate-500 font-semibold" x-text="(b.weekday_label || '') + ' · ' + (b.ad_date || '')"></div>
                                    <div class="flex gap-2 pt-2 border-t border-slate-100 no-print">
                                        <button x-show="!b.is_effectively_archived" @click="archiveItem('banners', b.id, 'archive')" class="px-3 py-1.5 rounded-xl bg-amber-50 text-amber-700 border border-amber-200 text-xs font-bold cursor-pointer">{{ $tr['archive'] }}</button>
                                        <button x-show="b.is_effectively_archived" @click="archiveItem('banners', b.id, 'restore')" class="px-3 py-1.5 rounded-xl bg-emerald-50 text-emerald-700 border border-emerald-200 text-xs font-bold cursor-pointer">{{ $tr['restore'] }}</button>
                                        <button @click="deleteResource('banners', b.id)" class="px-3 py-1.5 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">{{ $tr['delete'] }}</button>
                                    </div>
                                </div>
                            </div>
                        </template>
                    </div>
                </section>

                <!-- 9. NOTIFICATIONS (DATE/DAY + OLD ARCHIVE) -->
                <section x-show="tab === 'notifications'" x-cloak class="space-y-4">
                    <div class="flex flex-wrap gap-2 no-print">
                        <button @click="subTabs.notifications='send'" :class="subTabs.notifications==='send' ? 'bg-blue-600 text-white' : 'bg-white text-slate-700 border border-slate-200'" class="px-4 py-2 rounded-xl text-xs font-bold cursor-pointer">{{ $tr['send_new'] }}</button>
                        <button @click="subTabs.notifications='active'" :class="subTabs.notifications==='active' ? 'bg-blue-600 text-white' : 'bg-white text-slate-700 border border-slate-200'" class="px-4 py-2 rounded-xl text-xs font-bold cursor-pointer">{{ $tr['active_tab'] }}</button>
                        <button @click="subTabs.notifications='archived'" :class="subTabs.notifications==='archived' ? 'bg-blue-600 text-white' : 'bg-white text-slate-700 border border-slate-200'" class="px-4 py-2 rounded-xl text-xs font-bold cursor-pointer">{{ $tr['archive_tab'] }}</button>
                    </div>

                    <div x-show="subTabs.notifications === 'send'" class="bg-white rounded-2xl border border-slate-200 p-5 space-y-3 no-print">
                        <div class="grid sm:grid-cols-3 gap-3 text-xs">
                            <input x-model="forms.notif.notification_date" type="date" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <input x-model="forms.notif.end_date" type="date" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            <select x-model="forms.notif.type" class="h-10 px-3 rounded-xl bg-slate-50 border border-slate-200 font-bold">
                                <option value="general">General</option>
                                <option value="promo">Promo</option>
                                <option value="alert">Alert</option>
                                <option value="system">System</option>
                            </select>
                        </div>
                        <input x-model="forms.notif.title" type="text" placeholder="Title" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold">
                        <textarea x-model="forms.notif.message" rows="3" placeholder="Message" class="w-full p-3 rounded-xl bg-slate-50 border border-slate-200 text-xs font-semibold"></textarea>
                        <button @click="submitNotification()" class="px-5 py-2.5 rounded-xl bg-blue-600 text-white text-xs font-black cursor-pointer">{{ $tr['send_new'] }}</button>
                    </div>

                    <div x-show="subTabs.notifications !== 'send'" class="space-y-3">
                        <template x-for="n in filteredNotifications()" :key="n.id">
                            <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-2">
                                <div class="flex items-center justify-between gap-2">
                                    <span class="px-2.5 py-0.5 rounded-full bg-blue-50 text-blue-700 text-[11px] font-bold" x-text="(n.weekday_label || '') + ' · ' + (n.notification_date || '')"></span>
                                    <span class="text-xs font-bold text-slate-400" x-text="'#' + n.id"></span>
                                </div>
                                <div class="text-sm font-black text-slate-900" x-text="n.localized_title || n.title"></div>
                                <div class="text-xs text-slate-600" x-text="n.localized_message || n.message"></div>
                                <div class="flex gap-2 pt-2 border-t border-slate-100 no-print">
                                    <button x-show="!n.is_effectively_archived" @click="archiveItem('notifications', n.id, 'archive')" class="px-3 py-1.5 rounded-xl bg-amber-50 text-amber-700 border border-amber-200 text-xs font-bold cursor-pointer">{{ $tr['archive'] }}</button>
                                    <button x-show="n.is_effectively_archived" @click="archiveItem('notifications', n.id, 'restore')" class="px-3 py-1.5 rounded-xl bg-emerald-50 text-emerald-700 border border-emerald-200 text-xs font-bold cursor-pointer">{{ $tr['restore'] }}</button>
                                    <button @click="deleteResource('notifications', n.id)" class="px-3 py-1.5 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">{{ $tr['delete'] }}</button>
                                </div>
                            </div>
                        </template>
                    </div>
                </section>

                <!-- 10. TICKETS -->
                <section x-show="tab === 'tickets'" x-cloak class="space-y-3">
                    <template x-for="t in lists.tickets" :key="t.id">
                        <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-2">
                            <div class="flex items-center justify-between">
                                <span class="text-sm font-black text-slate-900" x-text="t.subject || ('#' + t.id)"></span>
                                <span class="px-2.5 py-0.5 rounded-full bg-slate-100 text-slate-700 text-[11px] font-bold" x-text="t.status"></span>
                            </div>
                            <div class="text-xs text-slate-600" x-text="t.user?.name || '-'"></div>
                            <div class="flex gap-2 pt-2 no-print">
                                <button @click="replyTicketPrompt(t)" class="px-3 py-1.5 rounded-xl bg-blue-50 text-blue-700 border border-blue-200 text-xs font-bold cursor-pointer">Reply</button>
                            </div>
                        </div>
                    </template>
                </section>

                <!-- 11. COUPONS -->
                <section x-show="tab === 'coupons'" x-cloak class="space-y-4">
                    <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
                        <template x-for="c in lists.coupons" :key="c.id">
                            <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-2">
                                <div class="flex items-center justify-between">
                                    <span class="text-sm font-black text-blue-700" x-text="c.code"></span>
                                    <span class="text-xs font-bold" x-text="c.is_active ? 'Active' : 'Inactive'"></span>
                                </div>
                                <div class="text-xs text-slate-600" x-text="(c.value || 0) + (c.type === 'percent' ? '%' : ' IQD')"></div>
                                <div class="flex gap-2 pt-2 border-t border-slate-100 no-print">
                                    <button @click="toggleCoupon(c.id)" class="px-3 py-1 rounded-xl bg-slate-100 text-slate-700 text-xs font-bold cursor-pointer">Toggle</button>
                                    <button @click="deleteResource('coupons', c.id)" class="px-3 py-1 rounded-xl bg-red-50 text-red-700 border border-red-200 text-xs font-bold cursor-pointer">{{ $tr['delete'] }}</button>
                                </div>
                            </div>
                        </template>
                    </div>
                </section>

                <!-- 12. FINANCE -->
                <section x-show="tab === 'finance'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 overflow-x-auto">
                        <table class="w-full text-xs">
                            <thead class="bg-slate-50 border-b border-slate-200 text-slate-600">
                                <tr>
                                    <th class="p-3 text-start">Ref</th>
                                    <th class="p-3 text-start">Method</th>
                                    <th class="p-3 text-start">IQD</th>
                                    <th class="p-3 text-start">{{ $tr['status'] }}</th>
                                    <th class="p-3 text-start">{{ $tr['date'] }}</th>
                                </tr>
                            </thead>
                            <tbody class="divide-y divide-slate-100">
                                <template x-for="tx in lists.transactions" :key="tx.id">
                                    <tr>
                                        <td class="p-3 font-black" x-text="tx.reference || ('#' + tx.id)"></td>
                                        <td class="p-3 font-bold" x-text="tx.method"></td>
                                        <td class="p-3 font-black text-emerald-700" x-text="formatMoney(tx.amount)"></td>
                                        <td class="p-3" x-text="tx.status"></td>
                                        <td class="p-3 text-slate-500" x-text="formatDate(tx.paid_at || tx.created_at)"></td>
                                    </tr>
                                </template>
                            </tbody>
                        </table>
                    </div>
                </section>

                <!-- 13. SYSTEM & STAFF -->
                <section x-show="tab === 'system'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-4 space-y-2">
                        <div class="text-sm font-black text-slate-900">{{ $tr['system'] }}</div>
                        <div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-3">
                            <template x-for="s in lists.staff" :key="s.id">
                                <div class="p-3 rounded-xl bg-slate-50 border border-slate-200 text-xs">
                                    <div class="font-black text-slate-900" x-text="s.name"></div>
                                    <div class="text-slate-500" x-text="(s.role || '') + ' · ' + (s.phone || s.email || '')"></div>
                                </div>
                            </template>
                        </div>
                    </div>
                </section>
                <!-- 14. MY ACCOUNT & PASSWORD -->
                <section x-show="tab === 'account'" x-cloak class="space-y-4">
                    <div class="bg-white rounded-2xl border border-slate-200 p-5 max-w-xl space-y-4">
                        <h3 class="text-sm font-black text-slate-900">{{ $tr['account'] }}</h3>
                        <div class="space-y-3 text-xs">
                            <div>
                                <label class="block font-bold text-slate-600 mb-1">{{ $tr['full_name'] }}</label>
                                <input x-model="forms.account.name" type="text" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            </div>
                            <div>
                                <label class="block font-bold text-slate-600 mb-1">{{ $tr['phone'] }}</label>
                                <input x-model="forms.account.phone" type="text" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            </div>
                            <div>
                                <label class="block font-bold text-slate-600 mb-1">{{ $tr['email'] }}</label>
                                <input x-model="forms.account.email" type="email" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            </div>
                            <hr class="border-slate-100 my-2">
                            <div>
                                <label class="block font-bold text-slate-600 mb-1">{{ $tr['cur_pass'] }}</label>
                                <input x-model="forms.account.current_password" type="password" placeholder="••••••••" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            </div>
                            <div>
                                <label class="block font-bold text-slate-600 mb-1">{{ $tr['new_pass'] }}</label>
                                <input x-model="forms.account.password" type="password" placeholder="••••••••" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            </div>
                            <div>
                                <label class="block font-bold text-slate-600 mb-1">{{ $tr['conf_pass'] }}</label>
                                <input x-model="forms.account.password_confirmation" type="password" placeholder="••••••••" class="w-full h-11 px-3 rounded-xl bg-slate-50 border border-slate-200 font-semibold">
                            </div>
                        </div>
                        <button @click="submitAccount()" class="px-5 py-2.5 rounded-xl bg-blue-600 text-white text-xs font-black cursor-pointer">{{ $tr['save'] }}</button>
                    </div>
                </section>
            </main>
        </div>
    </div>

    <script>
        function adminPanel() {
            const token = @js($apiToken);
            const locale = @js($loc);
            const perms = new Set(@js($permissions));
            const labels = @js($tr);

            return {
                tab: 'overview',
                sidebarOpen: false,
                toast: { show: false, message: '', error: false },
                stats: {},
                analytics: {},
                subTabs: { banners: 'active', notifications: 'send' },
                filters: { ordersQuery: '', ordersStatus: 'all', ordersDate: '', nursesQuery: '', labsQuery: '', patientsQuery: '' },
                lists: { orders: [], nurses: [], labs: [], drivers: [], patients: [], banners: [], notifications: [], tickets: [], coupons: [], transactions: [], staff: [] },
                forms: {
                    banner: { title: '', advertiser_name: '', price: '', ad_date: new Date().toISOString().slice(0, 10), end_date: '', payment_method: 'cash', image: null },
                    notif: { notification_date: new Date().toISOString().slice(0, 10), end_date: '', type: 'general', title: '', message: '' },
                    account: { name: @js($adminUser->name), phone: @js($adminUser->phone ?? ''), email: @js($adminUser->email ?? ''), current_password: '', password: '', password_confirmation: '' },
                },

                can(p) {
                    return perms.has(p) || @js($adminUser->role === 'admin');
                },

                visibleNav() {
                    const all = [
                        { id: 'overview', icon: '📊', label: labels.overview, show: true },
                        { id: 'orders', icon: '📦', label: labels.orders, show: this.can('manage_orders'), badge: this.stats.pending_orders || 0 },
                        { id: 'nurses', icon: '🏥', label: labels.nurses, show: this.can('manage_providers'), badge: this.stats.pending_nurses || 0 },
                        { id: 'labs', icon: '🧪', label: labels.labs, show: this.can('manage_providers'), badge: this.stats.pending_labs || 0 },
                        { id: 'drivers', icon: '🚑', label: labels.drivers, show: this.can('manage_providers'), badge: this.stats.pending_drivers || 0 },
                        { id: 'patients', icon: '👥', label: labels.patients, show: this.can('manage_users') },
                        { id: 'analytics', icon: '📈', label: labels.analytics, show: this.can('view_payments') },
                        { id: 'banners', icon: '🖼️', label: labels.banners, show: this.can('manage_content') },
                        { id: 'notifications', icon: '🔔', label: labels.notifications, show: this.can('manage_content') },
                        { id: 'tickets', icon: '🎫', label: labels.tickets, show: this.can('manage_content'), badge: this.stats.open_tickets || 0 },
                        { id: 'coupons', icon: '🏷️', label: labels.coupons, show: this.can('manage_content') },
                        { id: 'finance', icon: '💰', label: labels.finance, show: this.can('view_payments') },
                        { id: 'system', icon: '⚙️', label: labels.system, show: this.can('manage_staff') },
                        { id: 'account', icon: '🔐', label: labels.account, show: true },
                    ];
                    return all.filter(i => i.show);
                },

                currentTitle() {
                    const found = this.visibleNav().find(i => i.id === this.tab);
                    return found ? found.label : labels.overview;
                },

                overviewCards() {
                    return [
                        { id: 'orders', tab: 'orders', icon: '📦', label: labels.orders, count: this.stats.total_orders || 0, pending: this.stats.pending_orders || 0, bg: 'bg-amber-50' },
                        { id: 'nurses', tab: 'nurses', icon: '🏥', label: labels.nurses, count: this.stats.total_nurses || 0, pending: this.stats.pending_nurses || 0, bg: 'bg-emerald-50' },
                        { id: 'labs', tab: 'labs', icon: '🧪', label: labels.labs, count: this.stats.total_labs || 0, pending: this.stats.pending_labs || 0, bg: 'bg-sky-50' },
                        { id: 'drivers', tab: 'drivers', icon: '🚑', label: labels.drivers, count: this.stats.total_drivers || 0, pending: this.stats.pending_drivers || 0, bg: 'bg-indigo-50' },
                    ];
                },

                totalPending() {
                    return Number(this.stats.pending_orders || 0) + Number(this.stats.pending_nurses || 0) + Number(this.stats.pending_labs || 0) + Number(this.stats.pending_drivers || 0) + Number(this.stats.open_tickets || 0);
                },

                openFirstPending() {
                    if ((this.stats.pending_orders || 0) > 0) return this.switchSection('orders');
                    if ((this.stats.pending_nurses || 0) > 0) return this.switchSection('nurses');
                    if ((this.stats.pending_labs || 0) > 0) return this.switchSection('labs');
                    if ((this.stats.pending_drivers || 0) > 0) return this.switchSection('drivers');
                    this.switchSection('tickets');
                },

                async api(path, options = {}) {
                    const isForm = options.body instanceof FormData;
                    const headers = {
                        'Authorization': 'Bearer ' + token,
                        'Accept': 'application/json',
                        'Accept-Language': locale,
                        ...(isForm ? {} : { 'Content-Type': 'application/json' }),
                        ...(options.headers || {}),
                    };
                    const res = await fetch('/api' + path, { ...options, headers });
                    if (res.status === 204) return null;
                    const data = await res.json().catch(() => ({}));
                    if (!res.ok) throw new Error(data.message || ('HTTP ' + res.status));
                    return data;
                },

                notify(msg, error = false) {
                    this.toast = { show: true, message: msg, error };
                    setTimeout(() => { this.toast.show = false; }, 3500);
                },

                async init() {
                    await this.loadOverview();
                },

                async switchSection(id) {
                    this.tab = id;
                    this.sidebarOpen = false;
                    await this.refreshActive();
                },

                async refreshActive() {
                    try {
                        if (this.tab === 'overview') return await this.loadOverview();
                        if (this.tab === 'orders') { const d = await this.api('/admin/orders'); this.lists.orders = d.orders || d.data || []; }
                        if (this.tab === 'nurses') { this.lists.nurses = this.unwrap(await this.api('/admin/nurses')); }
                        if (this.tab === 'labs') { this.lists.labs = this.unwrap(await this.api('/admin/labs')); }
                        if (this.tab === 'drivers') { this.lists.drivers = this.unwrap(await this.api('/admin/drivers')); }
                        if (this.tab === 'patients') { this.lists.patients = this.unwrap(await this.api('/admin/patients')); }
                        if (this.tab === 'analytics') { const d = await this.api('/admin/analytics/overview'); this.analytics = d.data || {}; }
                        if (this.tab === 'banners') { this.lists.banners = this.unwrap(await this.api('/admin/banners')); }
                        if (this.tab === 'notifications') { this.lists.notifications = this.unwrap(await this.api('/admin/notifications?scope=admin')); }
                        if (this.tab === 'tickets') { this.lists.tickets = this.unwrap(await this.api('/admin/tickets')); }
                        if (this.tab === 'coupons') { this.lists.coupons = this.unwrap(await this.api('/admin/coupons')); }
                        if (this.tab === 'finance') { this.lists.transactions = this.unwrap(await this.api('/admin/transactions')); }
                        if (this.tab === 'system') { this.lists.staff = this.unwrap(await this.api('/admin/staff')); }
                        if (this.tab === 'account') {
                            const me = await this.api('/admin/me/profile');
                            this.forms.account.name = me.name || '';
                            this.forms.account.phone = me.phone || '';
                            this.forms.account.email = me.email || '';
                        }
                    } catch (e) { this.notify(e.message, true); }
                },

                async loadOverview() {
                    try { this.stats = await this.api('/admin/dashboard'); } catch (e) { this.notify(e.message, true); }
                },

                unwrap(d) {
                    if (Array.isArray(d)) return d;
                    if (d && Array.isArray(d.data)) return d.data;
                    return [];
                },

                filteredList(arr, q) {
                    const s = (q || '').trim().toLowerCase();
                    if (!s) return arr;
                    return arr.filter(x => JSON.stringify(x).toLowerCase().includes(s));
                },

                filteredOrders() {
                    return this.lists.orders.filter(o => {
                        if (this.filters.ordersStatus !== 'all' && o.status !== this.filters.ordersStatus) return false;
                        if (this.filters.ordersDate && String(o.created_at || '').slice(0, 10) !== this.filters.ordersDate) return false;
                        const q = (this.filters.ordersQuery || '').trim().toLowerCase();
                        if (q && !JSON.stringify(o).toLowerCase().includes(q)) return false;
                        return true;
                    });
                },

                filteredBanners() {
                    return this.lists.banners.filter(b => this.subTabs.banners === 'archived' ? !!b.is_effectively_archived : !b.is_effectively_archived);
                },

                filteredNotifications() {
                    return this.lists.notifications.filter(n => this.subTabs.notifications === 'archived' ? !!n.is_effectively_archived : !n.is_effectively_archived);
                },

                async updateOrderStatus(id, status) {
                    try { await this.api('/admin/orders/' + id + '/status', { method: 'PATCH', body: JSON.stringify({ status }) }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async replyOrderPrompt(o) {
                    const msg = prompt('Reply:', o.staff_reply || '');
                    if (!msg) return;
                    try { await this.api('/admin/orders/' + o.id + '/reply', { method: 'POST', body: JSON.stringify({ reply: msg }) }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async deleteOrder(id) {
                    if (!confirm('Delete?')) return;
                    try { await this.api('/admin/orders/' + id, { method: 'DELETE' }); this.notify('Deleted'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async providerAction(resource, id, action) {
                    try { await this.api('/admin/' + resource + '/' + id + '/' + action, { method: 'PATCH' }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async providerDelete(resource, id) {
                    if (!confirm('Delete?')) return;
                    try { await this.api('/admin/' + resource + '/' + id, { method: 'DELETE' }); this.notify('Deleted'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async addNursePrompt() {
                    const name = prompt('Name:');
                    if (!name) return;
                    const phone = prompt('Phone:') || '';
                    try { await this.api('/admin/nurses', { method: 'POST', body: JSON.stringify({ name, phone }) }); this.notify('Created'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async addLabPrompt() {
                    const name = prompt('Name:');
                    if (!name) return;
                    const phone = prompt('Phone:') || '';
                    try { await this.api('/admin/labs', { method: 'POST', body: JSON.stringify({ name, phone }) }); this.notify('Created'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async togglePatientBlock(id) {
                    try { await this.api('/admin/patients/' + id + '/toggle-block', { method: 'PATCH' }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async submitBanner() {
                    if (!this.forms.banner.image) return this.notify('Image required', true);
                    const fd = new FormData();
                    fd.append('title', this.forms.banner.title);
                    fd.append('advertiser_name', this.forms.banner.advertiser_name);
                    fd.append('price', this.forms.banner.price || 0);
                    fd.append('ad_date', this.forms.banner.ad_date);
                    if (this.forms.banner.end_date) fd.append('end_date', this.forms.banner.end_date);
                    fd.append('payment_method', this.forms.banner.payment_method);
                    fd.append('image', this.forms.banner.image);
                    try { await this.api('/admin/banners', { method: 'POST', body: fd }); this.notify('OK'); this.forms.banner.title = ''; this.forms.banner.price = ''; await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async submitNotification() {
                    if (!this.forms.notif.title || !this.forms.notif.message) return this.notify('Title and message required', true);
                    try {
                        await this.api('/admin/notifications', { method: 'POST', body: JSON.stringify(this.forms.notif) });
                        this.notify('OK');
                        this.forms.notif.title = '';
                        this.forms.notif.message = '';
                        this.subTabs.notifications = 'active';
                        await this.refreshActive();
                    } catch (e) { this.notify(e.message, true); }
                },

                async archiveItem(resource, id, op) {
                    try { await this.api('/admin/' + resource + '/' + id + '/' + op, { method: 'POST' }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async deleteResource(resource, id) {
                    if (!confirm('Delete?')) return;
                    try { await this.api('/admin/' + resource + '/' + id, { method: 'DELETE' }); this.notify('Deleted'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async toggleCoupon(id) {
                    try { await this.api('/admin/coupons/' + id + '/toggle', { method: 'PATCH' }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async replyTicketPrompt(t) {
                    const message = prompt('Reply:');
                    if (!message) return;
                    try { await this.api('/admin/tickets/' + t.id + '/reply', { method: 'POST', body: JSON.stringify({ message }) }); this.notify('OK'); await this.refreshActive(); } catch (e) { this.notify(e.message, true); }
                },

                async submitAccount() {
                    const payload = {
                        name: this.forms.account.name,
                        phone: this.forms.account.phone,
                        email: this.forms.account.email || null,
                    };
                    if (this.forms.account.password) {
                        payload.current_password = this.forms.account.current_password;
                        payload.password = this.forms.account.password;
                        payload.password_confirmation = this.forms.account.password_confirmation;
                    }
                    try {
                        const res = await this.api('/admin/me/profile', { method: 'PUT', body: JSON.stringify(payload) });
                        this.forms.account.current_password = '';
                        this.forms.account.password = '';
                        this.forms.account.password_confirmation = '';
                        this.notify(res.message || 'OK');
                    } catch (e) { this.notify(e.message, true); }
                },

                formatMoney(v) { return Number(v || 0).toLocaleString('en-US'); },
                formatDate(v) { return v ? String(v).slice(0, 10) : '-'; },
                formatDateWithDay(v) {
                    if (!v) return '-';
                    try { return new Date(v).toLocaleDateString(locale === 'en' ? 'en-US' : (locale === 'ar' ? 'ar-IQ' : 'en-GB'), { weekday: 'short', year: 'numeric', month: '2-digit', day: '2-digit' }); }
                    catch (_) { return String(v).slice(0, 10); }
                },
            };
        }
    </script>
</body>
</html>
