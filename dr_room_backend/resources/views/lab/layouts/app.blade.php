<!DOCTYPE html>
<html lang="ckb" dir="rtl">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>DrRoom - داشبۆردی تاقیگە</title>
    <link rel="icon" type="image/x-icon" href="{{ asset('favicon.ico') }}">
    <link rel="icon" type="image/png" sizes="32x32" href="{{ asset('favicon.png') }}">
    <script src="https://cdn.tailwindcss.com"></script>
    <link rel="stylesheet" href="/css/kurdish-font.css">
    <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" />
    <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
    <style>
        body { font-family: 'Rabar', 'Inter', sans-serif; background: #f3f7fc; color: #0f172a; margin: 0; }
        * { font-family: 'Rabar', sans-serif; box-sizing: border-box; }
        ::-webkit-scrollbar { width: 5px; }
        ::-webkit-scrollbar-track { background: transparent; }
        ::-webkit-scrollbar-thumb { background: rgba(29,78,216,0.24); border-radius: 10px; }
        ::-webkit-scrollbar-thumb:hover { background: rgba(29,78,216,0.42); }
        
        .table-responsive {
            width: 100%;
            overflow-x: auto;
            -webkit-overflow-scrolling: touch;
        }
        @media (max-width: 768px) {
            .dr-content { padding: 12px !important; }
            .grid { grid-template-columns: 1fr !important; }
            #orderModal > div { padding: 16px !important; width: 95% !important; margin: 10px !important; max-height: 95vh !important; }
        }

        .dr-sidebar {
            position: fixed; top: 0; right: 0; width: 270px; height: 100vh;
            background: #ffffff;
            border-left: 1px solid #dce6f5;
            z-index: 50; display: flex; flex-direction: column;
            transition: transform 0.35s cubic-bezier(0.4, 0, 0.2, 1); overflow: hidden;
        }
        .dr-sidebar.collapsed { transform: translateX(100%); }
        .dr-sidebar .logo-area { padding: 22px 20px; display: flex; align-items: center; gap: 12px; border-bottom: 1px solid #e8f0fb; background: #f8fbff; }
        .dr-sidebar .logo-icon { width: 42px; height: 42px; background: #eff6ff; border-radius: 12px; display: flex; align-items: center; justify-content: center; border: 1px solid #bfdbfe; }
        .dr-sidebar .logo-text { font-size: 1.35rem; font-weight: 800; color: #1d4ed8; letter-spacing: -0.02em; }

        .dr-sidebar nav { flex: 1; overflow-y: auto; padding: 16px 12px; }
        .dr-sidebar nav::-webkit-scrollbar { width: 3px; }
        .dr-sidebar nav::-webkit-scrollbar-thumb { background: #bfdbfe; border-radius: 10px; }

        .nav-item { display: flex; align-items: center; gap: 10px; padding: 11px 14px; border-radius: 12px; color: #475569; font-weight: 600; font-size: 0.88rem; cursor: pointer; transition: all 0.18s ease; text-decoration: none; border: 1px solid transparent; background: none; width: 100%; text-align: right; margin-bottom: 2px; }
        .nav-item:hover { background: #f4f8ff; color: #0f172a; }
        .nav-item.active { background: #eff6ff; color: #1d4ed8; border-color: #bfdbfe; font-weight: 800; }
        .nav-item svg { width: 20px; height: 20px; flex-shrink: 0; }
        .nav-item .chevron { margin-right: auto; margin-left: 0; transition: transform 0.25s ease; }
        .nav-item .chevron.open { transform: rotate(180deg); }

        .nav-sub { padding-right: 44px; padding-left: 8px; overflow: hidden; max-height: 0; transition: max-height 0.3s ease; }
        .nav-sub.open { max-height: 300px; }
        .nav-sub a { display: block; padding: 8px 12px; font-size: 0.82rem; color: #64748b; text-decoration: none; border-radius: 8px; transition: all 0.2s ease; font-weight: 500; }
        .nav-sub a:hover { color: #0f172a; background: #f4f8ff; }
        .nav-sub a.active { color: #1d4ed8; font-weight: 700; }

        .nav-label { font-size: 0.72rem; font-weight: 800; color: #94a3b8; text-transform: uppercase; letter-spacing: 0.06em; padding: 16px 14px 6px; }

        .sidebar-footer { padding: 16px; border-top: 1px solid #e8f0fb; background: #fafcff; }
        .logout-btn { display: flex; align-items: center; gap: 10px; padding: 11px 14px; border-radius: 12px; color: #dc2626; font-weight: 700; font-size: 0.88rem; cursor: pointer; transition: all 0.2s ease; border: 1px solid transparent; background: #fef2f2; width: 100%; text-align: right; }
        .logout-btn:hover { background: #fee2e2; border-color: #fecaca; color: #b91c1c; }
        .logout-btn svg { width: 20px; height: 20px; }

        .sidebar-overlay { position: fixed; inset: 0; background: rgba(15,23,42,0.45); backdrop-filter: blur(4px); z-index: 40; opacity: 0; pointer-events: none; transition: opacity 0.3s ease; }
        .sidebar-overlay.show { opacity: 1; pointer-events: auto; }

        .dr-main { margin-right: 270px; min-height: 100vh; min-width: 0; transition: margin-right 0.35s cubic-bezier(0.4, 0, 0.2, 1); }
        .dr-header { position: sticky; top: 0; z-index: 30; height: 68px; background: rgba(255,255,255,0.92); backdrop-filter: blur(16px); -webkit-backdrop-filter: blur(16px); border-bottom: 1px solid #dce6f5; display: flex; align-items: center; justify-content: space-between; padding: 0 24px; }
        .dr-header .menu-btn { display: none; width: 40px; height: 40px; border-radius: 10px; border: 1px solid #dce6f5; background: #f4f8ff; color: #1d4ed8; cursor: pointer; align-items: center; justify-content: center; transition: all 0.2s ease; }
        .dr-header .menu-btn:hover { background: #eff6ff; color: #1d4ed8; }
        .dr-header .menu-btn svg { width: 22px; height: 22px; }

        .header-profile { display: flex; align-items: center; gap: 12px; }
        .header-profile .info { text-align: right; }
        .header-profile .info .name { font-size: 0.88rem; font-weight: 800; color: #0f172a; }
        .header-profile .info .role { font-size: 0.75rem; color: #2563eb; font-weight: 600; }
        .header-profile .avatar { width: 40px; height: 40px; border-radius: 50%; background: #eff6ff; display: flex; align-items: center; justify-content: center; font-weight: 800; color: #1d4ed8; font-size: 1rem; overflow: hidden; border: 1.5px solid #bfdbfe; }
        .header-profile .avatar img { width: 100%; height: 100%; object-fit: cover; }

        .notif-btn { position: relative; width: 40px; height: 40px; border-radius: 12px; border: 1px solid #dce6f5; background: #f8fbff; color: #475569; cursor: pointer; display: flex; align-items: center; justify-content: center; transition: all 0.2s ease; }
        .notif-btn:hover { background: #eff6ff; color: #1d4ed8; }
        .notif-btn svg { width: 20px; height: 20px; }
        .notif-btn .dot { position: absolute; top: 8px; right: 8px; width: 8px; height: 8px; background: #ef4444; border-radius: 50%; border: 2px solid #fff; }

        .dr-content { padding: 24px; width: 100%; max-width: 1280px; margin: 0 auto; }

        @media (max-width: 1023px) {
            .dr-sidebar { transform: translateX(100%); }
            .dr-sidebar.open { transform: translateX(0); }
            .dr-main { margin-right: 0; }
            .dr-header .menu-btn { display: flex; }
            .header-profile .info { display: none; }
        }
        @media (max-width: 639px) {
            .dr-content { padding: 16px; }
            .dr-header { padding: 0 16px; height: 60px; }
        }

        @keyframes fadeUp { from { opacity: 0; transform: translateY(12px); } to { opacity: 1; transform: translateY(0); } }
        .fade-up { animation: fadeUp 0.5s ease forwards; }
    </style>
</head>
<body>

    @if(!request()->routeIs('staff.login') && !request()->routeIs('staff.register'))
        <div class="sidebar-overlay" id="sidebarOverlay" onclick="closeSidebar()"></div>

        <aside class="dr-sidebar" id="sidebar">
            <div class="logo-area">
                <div class="logo-icon" style="background: transparent;">
                    <img src="{{ asset('images/logo.png') }}" alt="DrRoom" style="width: 40px; height: 40px; border-radius: 12px; object-fit: contain;">
                </div>
                <span class="logo-text">DrRoom</span>
            </div>

            <nav>
                <div class="nav-label">سەرەکی</div>

                <a href="{{ route('lab.dashboard') }}" class="nav-item {{ request()->routeIs('lab.dashboard') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2V6zM14 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2V6zM4 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2v-2zM14 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2v-2z"/></svg>
                    داشبۆرد
                </a>

                <a href="{{ route('lab.patients.index') }}" class="nav-item {{ request()->routeIs('lab.patients.*') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2m-3 7h3m-3 4h3m-6-4h.01M9 16h.01"/></svg>
                    داواکارییەکان (Requests)
                </a>

                <div class="nav-label">پشکنینەکان</div>

                <a href="{{ route('lab.tests.index') }}" class="nav-item {{ request()->routeIs('lab.tests.index') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19.428 15.428a2 2 0 00-1.022-.547l-2.387-.477a6 6 0 00-3.86.517l-.318.158a6 6 0 01-3.86.517L6.05 15.21a2 2 0 00-1.806.547M8 4h8l-1 1v5.172a2 2 0 00.586 1.414l5 5c1.26 1.26.367 3.414-1.415 3.414H4.828c-1.782 0-2.674-2.154-1.414-3.414l5-5A2 2 0 009 10.172V5L8 4z"/></svg>
                    لیستی پشکنینەکان
                </a>

                <a href="{{ route('lab.packages.index') }}" class="nav-item {{ request()->routeIs('lab.packages.*') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M7 7h.01M7 3h5c.512 0 1.024.195 1.414.586l7 7a2 2 0 010 2.828l-7 7a2 2 0 01-2.828 0l-7-7A1.994 1.994 0 013 12V7a4 4 0 014-4z"/></svg>
                    پاکێج و ئۆفەرەکان
                </a>

                <a href="{{ route('lab.tests.create') }}" class="nav-item {{ request()->routeIs('lab.tests.create') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 4v16m8-8H4"/></svg>
                    زیادکردنی پشکنینی نوێ
                </a>

                <div class="nav-label">ئەنجام و پرۆفایل</div>

                <a href="{{ route('lab.results.index') }}" class="nav-item {{ request()->routeIs('lab.results.*') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z"/></svg>
                    ئەنجامەکانی پشکنین
                </a>

                <a href="{{ route('lab.reports.index') }}" class="nav-item {{ request()->routeIs('lab.reports.*') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 17v-2m3 2v-4m3 4v-6m2 10H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"/></svg>
                    حسابات و ڕاپۆرتەکان
                </a>

                <a href="{{ route('lab.reviews.index') }}" class="nav-item {{ request()->routeIs('lab.reviews.*') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M11.049 2.927c.3-.921 1.603-.921 1.902 0l1.519 4.674a1 1 0 00.95.69h4.915c.969 0 1.371 1.24.588 1.81l-3.976 2.888a1 1 0 00-.363 1.118l1.518 4.674c.3.922-.755 1.688-1.538 1.118l-3.976-2.888a1 1 0 00-1.176 0l-3.976 2.888c-.783.57-1.838-.197-1.538-1.118l1.518-4.674a1 1 0 00-.363-1.118l-3.976-2.888c-.784-.57-.38-1.81.588-1.81h4.914a1 1 0 00.951-.69l1.519-4.674z"/></svg>
                    هەڵسەنگاندن و فیدباک
                </a>

                <a href="{{ route('lab.profile.index') }}" class="nav-item {{ request()->routeIs('lab.profile.*') ? 'active' : '' }}">
                    <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z"/></svg>
                    ڕێکخستنی پرۆفایل
                </a>
            </nav>

            <div class="sidebar-footer">
                <form method="POST" action="{{ route('staff.logout') }}">
                    @csrf
                    <button type="submit" class="logout-btn">
                        <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M17 16l4-4m0 0l-4-4m4 4H7m6 4v1a3 3 0 01-3 3H6a3 3 0 01-3-3V7a3 3 0 013-3h4a3 3 0 013 3v1"/></svg>
                        چوونەدەرەوە
                    </button>
                </form>
            </div>
        </aside>

        <div class="dr-main" id="mainArea">
            <header class="dr-header">
                <div style="display:flex;align-items:center;gap:12px;">
                    <button class="menu-btn" id="menuBtn" onclick="toggleSidebar()">
                        <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 6h16M4 12h16M4 18h16"/></svg>
                    </button>
                    <div style="display:none;" id="mobileLogo">
                        <span style="font-size:1.15rem;font-weight:800;color:#1e293b;">DrRoom</span>
                    </div>
                </div>

                <div class="header-profile">
                    <button class="notif-btn">
                        <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 17h5l-1.405-1.405A2.032 2.032 0 0118 14.158V11a6.002 6.002 0 00-4-5.659V5a2 2 0 10-4 0v.341C7.67 6.165 6 8.388 6 11v3.159c0 .538-.214 1.055-.595 1.436L4 17h5m6 0v1a3 3 0 11-6 0v-1m6 0H9"/></svg>
                        <span class="dot"></span>
                    </button>
                    <div class="info">
                        <div class="name">تاقیگەی {{ explode(' ', Auth::user()->name)[0] }}</div>
                        <div class="role">سەرپەرشتیار</div>
                    </div>
                    <div class="avatar">
                        @if(Auth::user()->lab && Auth::user()->lab->profile_image)
                            <img src="{{ asset('storage/' . Auth::user()->lab->profile_image) }}" alt="Profile">
                        @else
                            {{ mb_substr(Auth::user()->name, 0, 1) }}
                        @endif
                    </div>
                </div>
            </header>

            <main class="dr-content">
                @yield('content')
            </main>
        </div>

        <script>
            function toggleSidebar() {
                const sidebar = document.getElementById('sidebar');
                const overlay = document.getElementById('sidebarOverlay');
                if (sidebar.classList.contains('open')) { closeSidebar(); } else { sidebar.classList.add('open'); overlay.classList.add('show'); }
            }
            function closeSidebar() { document.getElementById('sidebar').classList.remove('open'); document.getElementById('sidebarOverlay').classList.remove('show'); }

            let openMenu = null;
            function toggleNav(name) {
                const sub = document.getElementById('sub-' + name);
                const chev = document.getElementById('chevron-' + name);
                if (openMenu && openMenu !== name) { const ps = document.getElementById('sub-' + openMenu); const pc = document.getElementById('chevron-' + openMenu); if(ps) ps.classList.remove('open'); if(pc) pc.classList.remove('open'); }
                if (sub.classList.contains('open')) { sub.classList.remove('open'); if(chev) chev.classList.remove('open'); openMenu = null; } else { sub.classList.add('open'); if(chev) chev.classList.add('open'); openMenu = name; }
            }

            document.addEventListener('DOMContentLoaded', function() {
                const url = window.location.href.split('?')[0];
                document.querySelectorAll('.nav-sub a').forEach(link => { if (link.href && link.href.split('?')[0] === url) { link.classList.add('active'); const sub = link.closest('.nav-sub'); if(sub) { sub.classList.add('open'); const id = sub.id.replace('sub-',''); const c = document.getElementById('chevron-'+id); if(c) c.classList.add('open'); openMenu = id; } } });
                if (window.innerWidth < 1024) document.getElementById('mobileLogo').style.display = 'block';
                window.addEventListener('resize', () => { document.getElementById('mobileLogo').style.display = window.innerWidth < 1024 ? 'block' : 'none'; if (window.innerWidth >= 1024) closeSidebar(); });
            });
        </script>
    @else
        <main style="min-height:100vh;display:flex;align-items:center;justify-content:center;background:#f0f2f5;padding:16px;position:relative;overflow:hidden;">
            <div style="position:absolute;top:-20%;right:-10%;width:50%;height:50%;border-radius:50%;background:rgba(139,92,246,0.06);filter:blur(80px);pointer-events:none;"></div>
            <div style="position:absolute;bottom:-20%;left:-10%;width:40%;height:60%;border-radius:50%;background:rgba(124,58,237,0.06);filter:blur(80px);pointer-events:none;"></div>
            <div style="width:100%;max-width:1200px;margin:0 auto;position:relative;z-index:1;">@yield('content')</div>
        </main>
    @endif
    
    @yield('scripts')
    @stack('scripts')
</body>
</html>
