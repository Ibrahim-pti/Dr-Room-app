<?php

namespace App\Services;

use App\Models\AppNotification;
use App\Models\Order;
use App\Models\User;
use Illuminate\Support\Facades\Log;

class OrderNotificationService
{
    /**
     * Send notification to the patient when order status changes (Accepted, Rejected, Completed).
     */
    public static function notifyStatusChanged(Order $order, string $newStatus, ?string $customNote = null): void
    {
        $patientId = $order->patient_id;
        if (!$patientId) {
            return;
        }

        $serviceType = strtolower($order->service_type ?? 'general');

        // Titles and messages based on status & service type
        $titleKu = '';
        $titleKmr = '';
        $titleAr = '';
        $titleEn = '';
        $messageKu = '';
        $messageKmr = '';
        $messageAr = '';
        $messageEn = '';

        if ($newStatus === 'on_the_way') {
            $titleKu = 'لە ڕێگادایە 🚗';
            $titleKmr = 'د ڕێکێ دایە 🚗';
            $titleAr = 'في الطريق إليك 🚗';
            $titleEn = 'On the Way 🚗';

            if (str_contains($serviceType, 'nurse') || str_contains($serviceType, 'nursing')) {
                $messageKu = 'پەرستار لە ڕێگادایە بۆ لای تۆ.';
                $messageKmr = 'پەرستار د ڕێکێ دایە بۆ دەڤ تە.';
                $messageAr = 'الممرض في الطريق إليك الآن.';
                $messageEn = 'The nurse is on the way to your location.';
            } else {
                $messageKu = "داواکاری ژمارە #{$order->id} ئێستا لە ڕێگادایە بۆ لای تۆ.";
                $messageKmr = "داخازا ژمارە #{$order->id} نوکە د ڕێکێ دایە بۆ دەڤ تە.";
                $messageAr = "طلبك رقم #{$order->id} في الطريق إليك الآن.";
                $messageEn = "Your order #{$order->id} is now on the way.";
            }
        } elseif (in_array($newStatus, ['processing', 'accepted', 'approved', 'confirmed', 'in_progress'], true)) {
            $titleKu = 'داواکارییەکەت وەرگیرا و قبوڵکرا ✅';
            $titleKmr = 'داخازا تە هاتە وەرگرتن و پەسەندکرن ✅';
            $titleAr = 'تم قبول طلبك بنجاح ✅';
            $titleEn = 'Your Order Has Been Accepted ✅';

            if (str_contains($serviceType, 'nurse') || str_contains($serviceType, 'nursing')) {
                $nurseName = trim((string) ($order->assignedNurse?->name ?? $order->assignedDriver?->name ?? ''));
                $messageKu = $nurseName !== ''
                    ? "داواکاری پەرستاری #{$order->id} لەلایەن ({$nurseName}) وەرگیرا و بەم زووانە دەگاتە لات."
                    : "داواکاری پەرستارەکەت (#{$order->id}) وەرگیرا و بەم زووانە پەرستار دەگاتە لات.";
                $messageKmr = $nurseName !== ''
                    ? "داخازا پەرستاریێ #{$order->id} ژ لایێ ({$nurseName}) هاتە وەرگرتن و ب زووترین دەم دێ گەهیتە دەڤ تە."
                    : "داخازا تە یا پەرستاریێ (#{$order->id}) هاتە وەرگرتن و پەرستار دێ ب زوویی گەهیت.";
                $messageAr = $nurseName !== ''
                    ? "تم قبول طلب التمريض #{$order->id} من قبل ({$nurseName}) وسيصل إليك في أقرب وقت."
                    : 'تم قبول طلب الممرض وسيصل إليك في أقرب وقت.';
                $messageEn = $nurseName !== ''
                    ? "Your nursing request #{$order->id} was accepted by {$nurseName} and is on the way."
                    : 'Your nursing request was accepted. The nurse is on their way.';
            } elseif (str_contains($serviceType, 'pharmacy') || str_contains($serviceType, 'medicine')) {
                $messageKu = 'داواکاری دەرمانەکەت لە دەرمانخانە قبوڵکرا و ئێستا لە قۆناغی ئامادەکردندایە.';
                $messageKmr = 'داخازا دەرمانان ل دەرمانخانێ هاتە پەسەندکرن و نوکە د قۆناغا بەرهەڤکرنێ دایە.';
                $messageAr = 'تم قبول طلب الأدوية من الصيدلية وهو قيد التحضير الآن.';
                $messageEn = 'Your medication order has been accepted by the pharmacy and is being prepared.';
            } elseif (str_contains($serviceType, 'lab')) {
                $messageKu = 'داواکاری پشکنینەکەت لە تاقیگە قبوڵکرا.';
                $messageKmr = 'داخازا پشکنینا تە ل تاقیگەهێ هاتە پەسەندکرن.';
                $messageAr = 'تم قبول طلب التحليل في المختبر.';
                $messageEn = 'Your laboratory test request has been accepted.';
            } else {
                $messageKu = "داواکاری ژمارە #{$order->id} قبوڵکرا و لە قۆناغی جێبەجێکردندایە.";
                $messageKmr = "داخازا ژمارە #{$order->id} هاتە پەسەندکرن و د قۆناغا بجهئینانێ دایە.";
                $messageAr = "تم قبول طلبك رقم #{$order->id} وجاري معالجته.";
                $messageEn = "Your order #{$order->id} has been accepted and is processing.";
            }
        } elseif ($newStatus === 'cancelled' || $newStatus === 'rejected') {
            $titleKu = 'داواکارییەکەت ڕەتکرایەوە ❌';
            $titleKmr = 'داخازا تە هاتە ڕەتکرن ❌';
            $titleAr = 'تم رفض طلبك ❌';
            $titleEn = 'Your Request Was Declined ❌';

            if (str_contains($serviceType, 'nurse') || str_contains($serviceType, 'nursing')) {
                $messageKu = 'بەداخەوە داواکاری پەرستارەکەت ڕەتکرایەوە، تکایە دووبارە کاتێکی تر تاقی بکەرەوە.';
                $messageKmr = 'ب مخابنی داخازا تە یا پەرستاریێ هاتە ڕەتکرن، هیڤیدارین دەمەکێ دی هەول بدە.';
                $messageAr = 'نعتذر، تم رفض طلب التمريض، يرجى المحاولة في وقت لاحق.';
                $messageEn = 'Unfortunately, your nursing request was declined. Please try another time.';
            } elseif (str_contains($serviceType, 'pharmacy') || str_contains($serviceType, 'medicine')) {
                $messageKu = 'بەداخەوە داواکاری دەرمانەکەت ڕەتکرایەوە یان بەردەست نییە.';
                $messageKmr = 'ب مخابنی داخازا دەرمانان هاتە ڕەتکرن یان بەردەست نینە.';
                $messageAr = 'نعتذر، تم رفض طلب الأدوية أو غير متوفر حالياً.';
                $messageEn = 'Unfortunately, your pharmacy order was declined or is out of stock.';
            } elseif (str_contains($serviceType, 'lab')) {
                $messageKu = 'بەداخەوە داواکاری پشکنینەکەت لە تاقیگە ڕەتکرایەوە.';
                $messageKmr = 'ب مخابنی داخازا تە یا پشکنینێ ل تاقیگەهێ هاتە ڕەتکرن.';
                $messageAr = 'نعتذر، تم رفض طلب التحليل في المختبر.';
                $messageEn = 'Unfortunately, your lab request was declined.';
            } else {
                $messageKu = "داواکاری ژمارە #{$order->id} ڕەتکرایەوە.";
                $messageKmr = "داخازا ژمارە #{$order->id} هاتە ڕەتکرن.";
                $messageAr = "تم رفض طلبك رقم #{$order->id}.";
                $messageEn = "Your order #{$order->id} has been declined.";
            }
        } elseif ($newStatus === 'completed') {
            $titleKu = 'داواکارییەکەت تەواوبوو 🎉';
            $titleKmr = 'داخازا تە تەمام بوو 🎉';
            $titleAr = 'تم إكمال طلبك بنجاح 🎉';
            $titleEn = 'Your Order is Completed 🎉';

            if (str_contains($serviceType, 'lab')) {
                $messageKu = 'ئەنجامی پشکنینەکانی تاقیگەکەت ئامادەیە و تەواوبوو!';
                $messageKmr = 'ئەنجامێ پشکنینێن تاقیگەهێ یێ بەرهەڤە و تەمام بوو!';
                $messageAr = 'نتائج تحاليلك المخبرية جاهزة الآن!';
                $messageEn = 'Your lab test results are now ready!';
            } elseif (str_contains($serviceType, 'pharmacy')) {
                $messageKu = 'دەرمانەکانت بە سەرکەوتوویی گەیشتن و داواکارییەکەت تەواوبوو.';
                $messageKmr = 'دەرمانێن تە ب سەرکەفتی گەهشتن و داخازا تە تەمام بوو.';
                $messageAr = 'تم تسليم الأدوية بنجاح واكتمل طلبك.';
                $messageEn = 'Your medications were successfully delivered.';
            } else {
                $messageKu = "داواکاری ژمارە #{$order->id} بە سەرکەوتوویی تەواو کرا.";
                $messageKmr = "داخازا ژمارە #{$order->id} ب سەرکەفتی هاتە تەمامکرن.";
                $messageAr = "تم إكمال طلبك رقم #{$order->id} بنجاح.";
                $messageEn = "Your order #{$order->id} was completed successfully.";
            }
        }

        if (empty($titleKu)) {
            return;
        }

        if (
            $order->estimated_duration_minutes
            && !in_array($newStatus, ['completed', 'cancelled', 'rejected'], true)
        ) {
            $labels = $order->estimatedDurationLabels();
            if (!empty($labels['ckb'])) {
                $messageKu .= " (کاتی خەیانراو: {$labels['ckb']})";
            }
            if (!empty($labels['kmr'])) {
                $messageKmr .= " (دەمێ پێشبینیکری: {$labels['kmr']})";
            }
            if (!empty($labels['ar'])) {
                $messageAr .= " (الوقت المتوقع: {$labels['ar']})";
            }
            if (!empty($labels['en'])) {
                $messageEn .= " (Est. time: {$labels['en']})";
            }
        }

        if (!empty($customNote)) {
            $messageKu .= " ({$customNote})";
            $messageKmr .= " ({$customNote})";
            $messageAr .= " ({$customNote})";
            $messageEn .= " ({$customNote})";
        }

        $isCompletedLab = ($newStatus === 'completed') && str_contains($serviceType, 'lab');

        self::sendBatch([$patientId], [
            'title'       => $titleKu,
            'title_kmr'   => $titleKmr,
            'title_ar'    => $titleAr,
            'title_en'    => $titleEn,
            'message'     => $messageKu,
            'message_kmr' => $messageKmr,
            'message_ar'  => $messageAr,
            'message_en'  => $messageEn,
            'type'        => $isCompletedLab ? 'lab_result' : 'order_update',
            'data'        => [
                'target'       => $isCompletedLab ? 'lab_result' : 'order_details',
                'order_id'     => $order->id,
                'status'       => $newStatus,
                'service_type' => $serviceType,
            ],
        ], [
            'target'       => $isCompletedLab ? 'lab_result' : 'order_details',
            'order_id'     => (string) $order->id,
            'status'       => $newStatus,
            'service_type' => $serviceType,
            'type'         => $isCompletedLab ? 'lab_result' : 'order_status_update',
        ]);
    }

    /**
     * Notify only the nearest matched driver about an incoming delivery offer.
     */
    public static function notifyDriverOffer(Order $order, \App\Models\User $driver): void
    {
        $orderNumber = '#' . $order->id;
        $isLab = str_contains(strtolower($order->service_type ?? ''), 'lab');

        $driverTitle = $isLab ? 'ئەرکی نوێی نموونەی تاقیگە لە نزیکت 📍' : 'داواکاری گەیاندنی نوێ لە نزیکت 🛵';
        $driverTitleKmr = $isLab ? 'ئەرکێ نوو یێ نموونەیا تاقیگەهێ ل نێزیک تە 📍' : 'داخازا گەهاندنێ یا نوو ل نێزیک تە 🛵';
        $driverMsg = $isLab
            ? "داواکاری نموونەی تاقیگە {$orderNumber} بۆ تۆ نێردراوە. تکایە لە ئەپدا قبوڵی بکە یان ڕەتی بکەرەوە."
            : "داواکاری گەیاندنی دەرمان {$orderNumber} لە نزیکتە. تکایە لە ئەپدا قبوڵی بکە یان ڕەتی بکەرەوە.";
        $driverMsgKmr = $isLab
            ? "داخازا نموونەیا تاقیگەهێ {$orderNumber} بۆ تە هاتە فرێکرن. هیڤیدارین د ئەپێ دا وەربگرە یان ڕەت بکە."
            : "داخازا گەهاندنا دەرمانان {$orderNumber} ل نێزیک تەیە. هیڤیدارین د ئەپێ دا وەربگرە یان ڕەت بکە.";

        self::sendBatch([$driver->id], [
            'title'       => $driverTitle,
            'title_kmr'   => $driverTitleKmr,
            'title_ar'    => $isLab ? 'طلب توصيل عينة قريب منك 📍' : 'طلب توصيل دواء قريب منك 🛵',
            'title_en'    => $isLab ? 'Nearby Lab Sample Offer 📍' : 'Nearby Pharmacy Delivery Offer 🛵',
            'message'     => $driverMsg,
            'message_kmr' => $driverMsgKmr,
            'message_ar'  => "الطلب {$orderNumber} قريب من موقعك. يرجى القبول أو الرفض في التطبيق.",
            'message_en'  => "Order {$orderNumber} is nearby. Please accept or decline in the app.",
            'type'        => 'driver_offer',
            'data'        => [
                'target'       => 'driver_orders',
                'order_id'     => $order->id,
                'service_type' => $order->service_type,
            ],
        ], ['target' => 'driver_orders', 'order_id' => (string) $order->id, 'type' => 'driver_offer']);
    }

    /**
     * Notify both the driver and patient when a driver is assigned to an order.
     */
    public static function notifyDriverAssigned(Order $order, \App\Models\User $driver): void
    {
        $orderNumber = '#' . $order->id;
        $isLab = str_contains(strtolower($order->service_type ?? ''), 'lab');

        $driverTitle = $isLab ? 'ئەرکی گواستنەوەی نموونەی تاقیگە 🚗' : 'داواکاری گەیاندنی نوێ 📦';
        $driverTitleKmr = $isLab ? 'ئەرکێ ڤەگوهاستنا نموونەیا تاقیگەهێ 🚗' : 'داخازا گەهاندنێ یا نوو 📦';
        $driverMsg = $isLab
            ? "داواکاری نموونەی تاقیگە {$orderNumber} بۆ تۆ دیاریکرا. تکایە لە ئەپەکە وەریبگرە."
            : "داواکاری گەیاندنی دەرمان {$orderNumber} بۆ تۆ دیاریکرا. تکایە لە ئەپەکە وەریبگرە.";
        $driverMsgKmr = $isLab
            ? "داخازا نموونەیا تاقیگەهێ {$orderNumber} بۆ تە هاتە دیارکرن. هیڤیدارین د ئەپێ دا وەربگرە."
            : "داخازا گەهاندنا دەرمانان {$orderNumber} بۆ تە هاتە دیارکرن. هیڤیدارین د ئەپێ دا وەربگرە.";

        self::sendBatch([$driver->id], [
            'title'       => $driverTitle,
            'title_kmr'   => $driverTitleKmr,
            'title_ar'    => $isLab ? 'مهمة توصيل عينة مختبرية 🚗' : 'طلب توصيل جديد 📦',
            'title_en'    => $isLab ? 'New Lab Sample Pickup 🚗' : 'New Delivery Assignment 📦',
            'message'     => $driverMsg,
            'message_kmr' => $driverMsgKmr,
            'message_ar'  => "تم تعيين الطلب {$orderNumber} لك. يرجى مراجعته في التطبيق.",
            'message_en'  => "Order {$orderNumber} has been assigned to you.",
            'type'        => 'driver_assignment',
            'data'        => [
                'target'       => 'driver_orders',
                'order_id'     => $order->id,
                'service_type' => $order->service_type,
            ],
        ], ['target' => 'driver_orders', 'order_id' => (string) $order->id, 'type' => 'driver_assignment']);

        if ($order->patient_id) {
            self::sendBatch([$order->patient_id], [
                'title'       => 'کارمەندی گەیاندن دیاریکرا 🛵',
                'title_kmr'   => 'کارمەندێ گەهاندنێ هاتە دیارکرن 🛵',
                'title_ar'    => 'تم تعيين مندوب التوصيل 🛵',
                'title_en'    => 'Delivery Driver Assigned 🛵',
                'message'     => "کارمەندی گەیاندن ({$driver->name}) بۆ داواکارییەکەت {$orderNumber} دیاریکرا.",
                'message_kmr' => "کارمەندێ گەهاندنێ ({$driver->name}) بۆ داخازا تە {$orderNumber} هاتە دیارکرن.",
                'message_ar'  => "تم تعيين المندوب ({$driver->name}) لطلبك {$orderNumber}.",
                'message_en'  => "Driver {$driver->name} has been assigned to your order {$orderNumber}.",
                'type'        => 'order_update',
                'data'        => [
                    'target'       => 'order_details',
                    'order_id'     => $order->id,
                    'service_type' => $order->service_type,
                ],
            ], ['target' => 'order_details', 'order_id' => (string) $order->id, 'type' => 'delivery_status_update']);
        }
    }

    /**
     * Notify patient about real-time delivery milestone updates.
     */
    public static function notifyDeliveryStage(Order $order, string $stage): void
    {
        if (!$order->patient_id) {
            return;
        }

        $isLab = $order->isLabService();
        $isNursing = $order->isNursingService();
        $orderNumber = '#' . $order->id;

        [$titleKu, $msgKu, $titleKmr, $msgKmr, $titleAr, $msgAr, $titleEn, $msgEn] = match ($stage) {
            'accepted' => $isNursing ? [
                'پەرستار داواکارییەکەی وەرگرت ✅',
                "پەرستار داواکاری {$orderNumber}ی وەرگرت و ئامادەکاری دەکات بۆ هاتنە لات.",
                'پەرستار داخاز وەرگرت ✅',
                "پەرستار داخازا {$orderNumber} وەرگرت و بەرهەڤی دکەت بۆ هاتنە دەڤ تە.",
                'قبل الممرض الطلب ✅',
                "وافق الممرض على طلبك {$orderNumber} ويستعد للتوجه إليك.",
                'Nurse Accepted Order ✅',
                "A nurse has accepted order {$orderNumber} and is preparing to visit.",
            ] : [
                'کارمەندی گەیاندن داواکارییەکەی وەرگرت ✅',
                "شۆفێر داواکاری {$orderNumber}ی وەرگرت و ئامادەکاری بۆ گەیشتن دەکات.",
                'کارمەندێ گەهاندنێ داخاز وەرگرت ✅',
                "شۆفێر داخازا {$orderNumber} وەرگرت و بەرهەڤی دکەت بۆ گەهشتنێ.",
                'قبل المندوب الطلب ✅',
                "وافق مندوب التوصيل على طلبك {$orderNumber}.",
                'Driver Accepted Order ✅',
                "Your driver has accepted order {$orderNumber}.",
            ],
            'picked_up' => $isLab ? [
                'نموونەکەت وەرگیرا 🧪',
                "نموونەی پشکنین بۆ داواکاری {$orderNumber} وەرگیرا و دەگەیەنرێتە تاقیگە؛ تکایە چاوەڕێی ئەنجام بە.",
                'نموونەیا تە هاتە وەرگرتن 🧪',
                "نموونەیا پشکنینێ بۆ داخازا {$orderNumber} هاتە وەرگرتن و دێ گەهیننە تاقیگەهێ؛ هیڤیدارین چاڤەڕێی ئەنجامی بە.",
                'تم أخذ العينة بنجاح 🧪',
                "تم استلام عينة الفحص للطلب {$orderNumber} وجاري نقلها للمختبر، يرجى الانتظار لحين صدور النتيجة.",
                'Sample Collected 🧪',
                "Sample for order {$orderNumber} has been collected and is heading to the lab. Please wait for your results.",
            ] : [
                'دەرمانەکان لە دەرمانخانە وەرگیران 💊',
                "کارمەندی گەیاندن داواکاری {$orderNumber}ی لە دەرمانخانە وەرگرت.",
                'دەرمان ل دەرمانخانێ هاتنە وەرگرتن 💊',
                "کارمەندێ گەهاندنێ داخازا {$orderNumber} ژ دەرمانخانێ وەرگرت.",
                'تم استلام الأدوية من الصيدلية 💊',
                "استلم المندوب طلبك {$orderNumber} من الصيدلية.",
                'Order Picked Up 💊',
                "Your medication order {$orderNumber} was picked up from the pharmacy.",
            ],
            'on_the_way' => $isNursing ? [
                'پەرستار لە ڕێگادایە 🩺',
                "پەرستار بەڕێکەوتووە بەرەو شوێنەکەت؛ لەسەر نەخشە دەتوانیت شوێنەکەی ببینیت ({$orderNumber}).",
                'پەرستار د ڕێکێ دایە 🩺',
                "پەرستار بەر ب جهێ تە د ڕێکێ دایە؛ لسەر نەخشەی دشێی ب شێوێ ڕاستەوخۆ ببینی ({$orderNumber}).",
                'الممرض في الطريق إليك 🩺',
                "الممرض في طريقه الآن إلى موقعك، يمكنك تتبعه مباشرة على الخريطة ({$orderNumber}).",
                'Nurse On The Way 🩺',
                "Your nurse is on the way for order {$orderNumber}. Track live in the app.",
            ] : [
                'کارمەندی گەیاندن لە ڕێگادایە 🛵',
                "شۆفێر بەڕێکەوتووە و لەسەر نەخشە دەتوانیت شوێنەکەی ببینیت ({$orderNumber}).",
                'کارمەندێ گەهاندنێ د ڕێکێ دایە 🛵',
                "شۆفێر د ڕێکێ دایە و لسەر نەخشەی دشێی جهێ وی ببینی ({$orderNumber}).",
                'المندوب في الطريق إليك 🛵',
                "المندوب في طريقه الآن، يمكنك تتبعه مباشرة على الخريطة ({$orderNumber}).",
                'Driver On The Way 🛵',
                "Your driver is on the way for order {$orderNumber}. Track live in the app.",
            ],
            'arrived' => $isNursing ? [
                'پەرستار گەیشتە شوێنەکە 📍',
                "پەرستار گەیشتە لای تۆ بۆ داواکاری {$orderNumber}.",
                'پەرستار گەهشتە جهێ تە 📍',
                "پەرستار گەهشتە دەڤ تە بۆ داخازا {$orderNumber}.",
                'وصل الممرض إلى موقعك 📍',
                "وصل الممرض إلى عنوانك للطلب {$orderNumber}.",
                'Nurse Arrived 📍',
                "Your nurse has arrived for order {$orderNumber}.",
            ] : [
                'کارمەندی گەیاندن گەیشتە شوێنەکە 📍',
                "کارمەندی گەیاندن گەیشتە لای تۆ بۆ داواکاری {$orderNumber}.",
                'کارمەندێ گەهاندنێ گەهشتە جهێ تە 📍',
                "کارمەندێ گەهاندنێ گەهشتە دەڤ تە بۆ داخازا {$orderNumber}.",
                'وصل المندوب إلى موقعك 📍',
                "المندوب وصل إلى العنوان للطلب {$orderNumber}.",
                'Driver Arrived 📍',
                "Your driver has arrived with order {$orderNumber}.",
            ],
            'delivered' => $isLab ? [
                'نموونە گەیەنرایە تاقیگە 🎉',
                "نموونەی داواکاری {$orderNumber} بە سەلامەتی گەیشتە تاقیگە؛ تکایە چاوەڕێ بە تا ئەنجام دەردەچێت.",
                'نموونە گەهشتە تاقیگەهێ 🎉',
                "نموونەیا داخازا {$orderNumber} ب سلامەتی گەهشتە تاقیگەهێ؛ هیڤیدارین چاڤەڕێ بە هەتا ئەنجام دەرکەڤیت.",
                'وصلت العينة إلى المختبر 🎉',
                "تم تسليم عينة الطلب {$orderNumber} إلى المختبر بنجاح، يرجى انتظار النتائج.",
                'Sample Delivered to Lab 🎉',
                "Sample for order {$orderNumber} arrived at the lab. Please wait while your results are prepared.",
            ] : ($isNursing ? [
                'خزمەتگوزاری پەرستاری تەواوکرا 🎉',
                "خزمەتگوزاری پەرستاری بۆ داواکاری {$orderNumber} بە سەرکەوتوویی تەواو کرا. هیوای تەندروستی باش.",
                'خزمەتگوزاریا پەرستاریێ تەمام بوو 🎉',
                "خزمەتگوزاریا پەرستاریێ بۆ داخازا {$orderNumber} ب سەرکەفتی هاتە تەمامکرن. هیڤییا ساخلمیێ بۆ تە.",
                'تم إكمال خدمة التمريض 🎉',
                "تم إكمال خدمة التمريض للطلب {$orderNumber} بنجاح.",
                'Nursing Service Completed 🎉',
                "Nursing care for order {$orderNumber} has been completed.",
            ] : [
                'داواکاری گەیەنرا و ڕادەستکرا 🎉',
                "داواکاری {$orderNumber} بە سەرکەوتوویی ڕادەست کرا. هیوای تەندروستی باش.",
                'داخاز هاتە گەهاندن و تەمام بوو 🎉',
                "داخازا {$orderNumber} ب سەرکەفتی هاتە گەهاندن. هیڤییا ساخلمیێ بۆ تە.",
                'تم تسليم الطلب بنجاح 🎉',
                "تم تسليم طلبك {$orderNumber} بنجاح.",
                'Order Delivered 🎉',
                "Your order {$orderNumber} has been delivered.",
            ]),
            default => [null, null, null, null, null, null, null, null],
        };

        if (!$titleKu) {
            return;
        }

        self::sendBatch([$order->patient_id], [
            'title'       => $titleKu,
            'title_kmr'   => $titleKmr,
            'title_ar'    => $titleAr,
            'title_en'    => $titleEn,
            'message'     => $msgKu,
            'message_kmr' => $msgKmr,
            'message_ar'  => $msgAr,
            'message_en'  => $msgEn,
            'type'        => 'order_update',
            'data'        => [
                'target'          => 'order_details',
                'order_id'        => $order->id,
                'delivery_status' => $stage,
                'service_type'    => $order->service_type,
            ],
        ], [
            'target'          => 'order_details',
            'order_id'        => (string) $order->id,
            'delivery_status' => $stage,
            'service_type'    => $order->service_type,
            'type'            => 'delivery_status_update',
        ]);
    }

    /**
     * Send AppNotification rows and localized FCM pushes to a list of user IDs safely.
     */
    private static function sendBatch(array $userIds, array $payload, array $fcmData = []): void
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $userIds))));
        if ($ids === []) {
            return;
        }

        if (empty($payload['title_kmr'])) {
            $payload['title_kmr'] = $payload['title'] ?? '';
        }
        if (empty($payload['message_kmr'])) {
            $payload['message_kmr'] = $payload['message'] ?? '';
        }

        try {
            foreach ($ids as $uid) {
                AppNotification::create(array_merge($payload, ['user_id' => $uid]));
            }
            $titles = [
                'ckb' => (string) ($payload['title'] ?? ''),
                'kmr' => (string) ($payload['title_kmr'] ?? $payload['title'] ?? ''),
                'ar'  => (string) ($payload['title_ar'] ?? $payload['title'] ?? ''),
                'en'  => (string) ($payload['title_en'] ?? $payload['title'] ?? ''),
            ];
            $messages = [
                'ckb' => (string) ($payload['message'] ?? ''),
                'kmr' => (string) ($payload['message_kmr'] ?? $payload['message'] ?? ''),
                'ar'  => (string) ($payload['message_ar'] ?? $payload['message'] ?? ''),
                'en'  => (string) ($payload['message_en'] ?? $payload['message'] ?? ''),
            ];

            $users = \App\Models\User::whereIn('id', $ids)->get(['id', 'locale']);
            $grouped = [];
            foreach ($users as $u) {
                $loc = \App\Support\ApiLocale::normalize($u->locale ?? null) ?? 'ckb';
                $grouped[$loc][] = (int) $u->id;
            }
            if ($grouped === []) {
                $grouped['ckb'] = $ids;
            }

            $fcm = app(FcmService::class);
            foreach ($grouped as $loc => $locIds) {
                $fcm->sendToUsers(
                    $locIds,
                    \App\Support\ApiLocale::pick($titles, $loc),
                    \App\Support\ApiLocale::pick($messages, $loc),
                    $fcmData
                );
            }
        } catch (\Throwable $e) {
            Log::error('Batch notification failed: ' . $e->getMessage());
        }
    }

    /**
     * Send AppNotification & Firebase FCM push when a Wayl online payment completes.
     */
    public static function notifyPaymentCompleted(\App\Models\Transaction $tx, ?Order $order = null): void
    {
        if (! $tx->user_id) {
            return;
        }

        $amountFormatted = number_format((float) $tx->amount, 0);
        $method = (string) ($tx->meta['wayl_payment_method'] ?? $tx->method ?? 'Wayl');
        $orderRef = $order ? " #{$order->id}" : '';

        self::sendBatch([$tx->user_id], [
            'title'       => 'پارەدانی ئۆنلاین سەرکەوتوو بوو 💳',
            'title_kmr'   => 'پارەدانا ئۆنلاین سەرکەفتی بوو 💳',
            'title_ar'    => 'تم تأكيد الدفع الإلكتروني بنجاح 💳',
            'title_en'    => 'Online Payment Confirmed 💳',
            'message'     => "بڕی {$amountFormatted} IQD بۆ داواکاری{$orderRef} لە ڕێگەی {$method} بە سەرکەوتوویی وەرگیرا.",
            'message_kmr' => "کوژمێ {$amountFormatted} IQD بۆ داخازا{$orderRef} ب ڕێکا {$method} ب سەرکەفتی هاتە وەرگرتن.",
            'message_ar'  => "تم استلام مبلغ {$amountFormatted} IQD للطلب{$orderRef} عبر {$method} بنجاح.",
            'message_en'  => "Payment of {$amountFormatted} IQD for order{$orderRef} via {$method} succeeded.",
            'type'        => 'payment_confirmed',
            'data'        => [
                'target'         => $order ? 'order_details' : 'home',
                'order_id'       => $order?->id,
                'reference'      => $tx->reference,
                'payment_method' => $method,
            ],
        ], [
            'target'    => $order ? 'order_details' : 'home',
            'order_id'  => $order ? (string) $order->id : '',
            'reference' => (string) $tx->reference,
            'type'      => 'payment_confirmed',
        ]);
    }

    /**
     * Notify patient, admins/staff, and any directly assigned provider when a new order is placed.
     */
    public static function notifyOrderCreated(Order $order): void
    {
        $serviceType = strtolower(trim((string) ($order->service_type ?? '')));
        $orderNumber = '#' . $order->id;
        $isPharm = str_contains($serviceType, 'pharmac') || str_contains($serviceType, 'medic') || str_contains($serviceType, 'دەرمان');
        $isLab = str_contains($serviceType, 'lab') || str_contains($serviceType, 'تاقیگە');

        $serviceKu = $isPharm ? 'دەرمانخانە' : ($isLab ? 'پشکنینی تاقیگە' : 'پەرستاری ماڵەوە');
        $serviceKmr = $isPharm ? 'دەرمانخانە' : ($isLab ? 'پشکنینا تاقیگەهێ' : 'پەرستاریا مالێ');
        $serviceAr = $isPharm ? 'الصيدلية' : ($isLab ? 'المختبر الطبي' : 'التمريض المنزلي');
        $serviceEn = $isPharm ? 'Pharmacy Order' : ($isLab ? 'Lab Test Order' : 'Home Nursing');

        // 1. Patient order receipt confirmation
        if ($order->patient_id) {
            self::sendBatch([$order->patient_id], [
                'title'       => "داواکاری {$orderNumber} تۆمارکرا ✅",
                'title_kmr'   => "داخازا {$orderNumber} هاتە تۆمارکرن ✅",
                'title_ar'    => "تم تسجيل الطلب {$orderNumber} ✅",
                'title_en'    => "Order {$orderNumber} Placed ✅",
                'message'     => "داواکارییەکەت ({$serviceKu}) بە سەرکەوتوویی گەیشت و کاری لەسەر دەکرێت.",
                'message_kmr' => "داخازا تە ({$serviceKmr}) ب سەرکەفتی گەهشت و کار لسەر دهێتە کرن.",
                'message_ar'  => "تم استلام طلبك ({$serviceAr}) بنجاح وجاري متابعته.",
                'message_en'  => "Your {$serviceEn} has been received successfully.",
                'type'        => 'order_update',
                'data'        => [
                    'target'       => 'order_details',
                    'order_id'     => $order->id,
                    'service_type' => $serviceType,
                ],
            ], [
                'target'       => 'order_details',
                'order_id'     => (string) $order->id,
                'service_type' => $serviceType,
                'type'         => 'order_created',
            ]);
        }

        // 2. Admin & Staff alert
        $adminIds = User::whereIn('role', ['admin', 'staff'])->pluck('id')->all();
        $patientName = trim((string) ($order->patient?->name ?? ($order->patient_details['name'] ?? 'نەخۆش')));
        $totalIqd = number_format((float) $order->total_price, 0);

        self::sendBatch($adminIds, [
            'title'       => "داواکاری نوێ {$orderNumber} ({$serviceKu}) 🛎️",
            'title_kmr'   => "داخازەکا نوو {$orderNumber} ({$serviceKmr}) 🛎️",
            'title_ar'    => "طلب جديد {$orderNumber} ({$serviceAr}) 🛎️",
            'title_en'    => "New {$serviceEn} {$orderNumber} 🛎️",
            'message'     => "{$patientName} داواکارییەکی {$serviceKu} بە بڕی {$totalIqd} د.ع تۆمارکرد.",
            'message_kmr' => "{$patientName} داخازەکا {$serviceKmr} ب کوژمێ {$totalIqd} د.ع تۆمارکر.",
            'message_ar'  => "سجل {$patientName} طلباً جديداً بقيمة {$totalIqd} د.ع.",
            'message_en'  => "{$patientName} placed a new {$serviceEn} totaling {$totalIqd} IQD.",
            'type'        => 'admin_notice',
            'data'        => [
                'target'       => 'admin_orders',
                'order_id'     => $order->id,
                'service_type' => $serviceType,
            ],
        ], [
            'target'   => 'admin_orders',
            'order_id' => (string) $order->id,
            'type'     => 'admin_new_order',
        ]);

        // 3. Assigned Provider (Pharmacy / Lab / Nurse) if selected at order creation
        $providerIds = array_values(array_diff(array_filter([
            $order->assigned_pharmacy_id,
            $order->assigned_lab_id,
            $order->assigned_nurse_id,
        ]), $adminIds));

        if ($providerIds !== []) {
            self::sendBatch($providerIds, [
                'title'       => "داواکارییەکی نوێت بۆ هات ({$orderNumber}) 📦",
                'title_kmr'   => "داخازەکا نوو بۆ تە هات ({$orderNumber}) 📦",
                'title_ar'    => "وصلك طلب جديد ({$orderNumber}) 📦",
                'title_en'    => "New Order Received ({$orderNumber}) 📦",
                'message'     => "نەخۆش {$patientName} داواکاری {$serviceKu}ـی ناردووە.",
                'message_kmr' => "نەخۆش {$patientName} داخازا {$serviceKmr} فرێکریە.",
                'message_ar'  => "أرسل المريض {$patientName} طلباً جديداً.",
                'message_en'  => "Patient {$patientName} submitted a new {$serviceEn}.",
                'type'        => 'order_update',
                'data'        => [
                    'target'       => 'provider_orders',
                    'order_id'     => $order->id,
                    'service_type' => $serviceType,
                ],
            ], [
                'target'   => 'provider_orders',
                'order_id' => (string) $order->id,
                'type'     => 'provider_new_order',
            ]);
        }

        // 4. Broadcast unassigned nursing requests to all approved nurses (web + mobile)
        if (!$isPharm && !$isLab && empty($order->assigned_nurse_id)) {
            $webNurseIds = User::where('role', 'nurse')
                ->where(fn ($q) => $q->where('status', 'approved')->orWhereNull('status'))
                ->pluck('id')
                ->all();
            $mobileNurseIds = User::where('role', 'driver')
                ->where('status', 'approved')
                ->whereHas('driver', function ($q) {
                    $q->whereIn('applicant_role', ['mobile_nurse', 'both'])
                      ->orWhere('notes', 'like', '%mobile_nurse%')
                      ->orWhere('notes', 'like', '%"applicant_role":"both"%');
                })
                ->with('driver')
                ->get()
                ->filter(fn (User $u) => in_array($u->driver?->resolvedFieldProfile()['applicant_role'] ?? '', ['mobile_nurse', 'both'], true))
                ->pluck('id')
                ->all();
            $nursePoolIds = array_values(array_diff(array_merge($webNurseIds, $mobileNurseIds), $adminIds));

            if ($nursePoolIds !== []) {
                self::sendBatch($nursePoolIds, [
                    'title'       => "داواکاری نوێی پەرستاری ({$orderNumber}) 🩺",
                    'title_kmr'   => "داخازا نوو یا پەرستاریێ ({$orderNumber}) 🩺",
                    'title_ar'    => "طلب تمريض جديد ({$orderNumber}) 🩺",
                    'title_en'    => "New Nursing Request ({$orderNumber}) 🩺",
                    'message'     => "نەخۆش {$patientName} داواکاری پەرستاری ناردووە. دەتوانیت داواکارییەکە وەربگریت و قبوڵی بکەیت.",
                    'message_kmr' => "نەخۆش {$patientName} داخازا پەرستاریێ فرێکریە. تو دشێی وەربگری و پەسەند بکەی.",
                    'message_ar'  => "أرسل المريض {$patientName} طلب تمريض جديداً. يمكنك قبوله الآن.",
                    'message_en'  => "Patient {$patientName} submitted a new nursing request. Open to accept it.",
                    'type'        => 'nurse_pool_order',
                    'data'        => [
                        'target'       => 'driver_orders',
                        'order_id'     => $order->id,
                        'service_type' => $serviceType,
                    ],
                ], [
                    'target'       => 'driver_orders',
                    'order_id'     => (string) $order->id,
                    'service_type' => $serviceType,
                    'type'         => 'nurse_pool_order',
                ]);
            }
        }
    }

    /**
     * Notify the patient when Dr. Room staff / nurse sends a direct reply to their order or prescription.
     */
    public static function notifyStaffReply(Order $order, string $reply, ?User $replier = null): void
    {
        if (!$order->patient_id) {
            return;
        }

        $trimmed = trim($reply);
        if ($trimmed === '') {
            return;
        }

        $orderNumber = '#' . $order->id;
        $order->loadMissing('assignedNurse', 'staffReplyAuthor');
        $author = $replier ?? $order->staffReplyAuthor ?? $order->assignedNurse;

        $authorCkb = trim((string) ($author?->name ?: ($author?->name_en ?: 'ستافی دکتۆر ڕووم')));
        $authorKmr = trim((string) ($author?->name_kmr ?: ($author?->name ?: 'ستافێ دکتۆر رووم')));
        $authorAr = trim((string) ($author?->name_ar ?: ($author?->name ?: 'طاقم دكتور روم')));
        $authorEn = trim((string) ($author?->name_en ?: ($author?->name ?: 'Dr. Room Staff')));

        $preview = mb_strlen($trimmed) > 140 ? mb_substr($trimmed, 0, 140) . '…' : $trimmed;

        self::sendBatch([$order->patient_id], [
            'title'       => "وەڵامی ستافی دکتۆر ڕووم ({$orderNumber}) 💬",
            'title_kmr'   => "بەرسڤا ستافێ دکتۆر رووم ({$orderNumber}) 💬",
            'title_ar'    => "رد طاقم دكتور روم ({$orderNumber}) 💬",
            'title_en'    => "Dr. Room Staff Reply ({$orderNumber}) 💬",
            'message'     => "{$authorCkb}: {$preview}",
            'message_kmr' => "{$authorKmr}: {$preview}",
            'message_ar'  => "{$authorAr}: {$preview}",
            'message_en'  => "{$authorEn}: {$preview}",
            'type'        => 'staff_reply',
            'data'        => [
                'target'       => 'order_details',
                'order_id'     => $order->id,
                'service_type' => (string) ($order->service_type ?? 'nursing'),
                'staff_reply'  => $trimmed,
            ],
        ], [
            'target'       => 'order_details',
            'order_id'     => (string) $order->id,
            'service_type' => (string) ($order->service_type ?? 'nursing'),
            'type'         => 'staff_reply',
        ]);
    }
}
