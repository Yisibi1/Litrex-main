<?php
/**
 * Litrex Telegram PDF Monitor Bridge v2.1
 * 100% Güvenli, Bağımsız ve Tamamen Pulsuz Eklenti Köprüsü
 * - Range/Partial Content (HTTP 206) tam dəstəyi ilə ultra-sürətli PDF axını
 * - ID əsaslı uzaq endirmə (Unicode və Türk simvolları problemi aradan qaldırıldı)
 * - Təhlükəsiz HTTPS bağlantısı
 * - Yerli keşləmə ilə gecikməsiz cavab
 * - VİP və Jeton qiymətlərinin düzgün xəritələnməsi
 */

error_reporting(0);
ini_set('display_errors', 0);
set_time_limit(60);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: *');

$action = $_GET['action'] ?? 'dashboard';

$host = $_SERVER['HTTP_HOST'] ?? 'olibrary.space';
$base_url = "https://{$host}";
$remote_api = "http://159.195.71.32:5000";

// ==================== TƏHLÜKƏSİZLİK YOXLANIŞI ====================
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    exit;
}

$app_key = $_SERVER['HTTP_X_OLIBRARY_KEY'] ?? '';
if (empty($app_key) && function_exists('getallheaders')) {
    $headers = getallheaders();
    $headers_lower = array_change_key_case($headers, CASE_LOWER);
    $app_key = $headers_lower['x-olibrary-key'] ?? '';
}

$user_agent = $_SERVER['HTTP_USER_AGENT'] ?? '';

// Oxuma və Cover axınları üçün yüngülləşdirilmiş yoxlanış
if ($action === 'cover' || $action === 'read') {
    // Media və PDF axınları bütün mobil oxuyucular və brauzerlər üçün açıqdır
} else {
    // Katalog məlumatları üçün ciddi yoxlanış
    header('Content-Type: application/json; charset=utf-8');
    if ($app_key !== 'Litrex_Secret_Addon_Token_2026_Secure' || strpos($user_agent, 'LitrexOfficialApp') === false) {
        http_response_code(403);
        echo json_encode(["error" => "Erişim reddedildi. Yetkisiz istemci."], JSON_UNESCAPED_UNICODE);
        exit;
    }
}
// ==================== TƏHLÜKƏSİZLİK YOXLANIŞININ SONU ============

// ==================== COVER ÜZ QABIĞI (Ultra Fast Stream) ====================
if ($action === 'cover') {
    $filename = $_GET['filename'] ?? '';
    $filename = basename($filename);
    
    $remote_url = $remote_api . "/api/covers/" . rawurlencode($filename);
    
    $ch = curl_init();
    curl_setopt($ch, CURLOPT_URL, $remote_url);
    curl_setopt($ch, CURLOPT_FOLLOWLOCATION, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 15);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, false);
    
    curl_setopt($ch, CURLOPT_HEADERFUNCTION, function($curl, $header) {
        $len = strlen($header);
        $header_clean = trim($header);
        if (empty($header_clean)) return $len;
        
        if (preg_match('#^HTTP/[\d\.]+\s+(\d+)#i', $header_clean, $m)) {
            http_response_code((int)$m[1]);
            return $len;
        }
        
        $forward_prefixes = ['Content-Type:', 'Content-Length:', 'Cache-Control:', 'ETag:', 'Last-Modified:'];
        foreach ($forward_prefixes as $pfx) {
            if (stripos($header_clean, $pfx) === 0) {
                header($header_clean);
                break;
            }
        }
        return $len;
    });
    
    curl_exec($ch);
    curl_close($ch);
    exit;
}

// ==================== PDF OKUMA OKUYUCUSU (Range & Partial Content Destekli) ====================
if ($action === 'read') {
    $raw_fn = $_GET['filename'] ?? '';
    $id = $_GET['id'] ?? '';
    
    // 1. Əgər ID birbaşa verilibsə və ya filename-də varsa:
    $clean_id = '';
    if (!empty($id)) {
        $clean_id = preg_replace('/[^0-9]/', '', $id);
    } elseif (preg_match('/pdfmon_(\d+)/i', $raw_fn, $m)) {
        $clean_id = $m[1];
    } elseif (preg_match('/^(\d+)\.pdf$/i', basename($raw_fn), $m)) {
        $clean_id = $m[1];
    }
    
    // 2. Əgər ID tapılmadısa, keşlənmiş məlumatlar içindən fayl adına görə axtar
    if (empty($clean_id) && !empty($raw_fn)) {
        $cache_file = '/tmp/tgaddons_cache_pdfs.json';
        if (file_exists($cache_file)) {
            $cached_data = json_decode(file_get_contents($cache_file), true);
            if (is_array($cached_data)) {
                $target_fn = basename($raw_fn);
                foreach ($cached_data as $b) {
                    if ($b['filename'] === $target_fn || basename($b['filename']) === $target_fn) {
                        $clean_id = (string)$b['id'];
                        break;
                    }
                }
            }
        }
    }
    
    // ID vasitəsilə uzaq serverdən çək (Unicode və Türk simvolları problemi aradan qalxır)
    if (!empty($clean_id)) {
        $remote_url = $remote_api . "/api/download/" . $clean_id . ".pdf";
    } else {
        $remote_url = $remote_api . "/api/download/" . rawurlencode(basename($raw_fn));
    }
    
    // Range və User-Agent başlıqlarını hazırlayırıq
    $headers_to_send = [];
    if (isset($_SERVER['HTTP_RANGE'])) {
        $headers_to_send[] = 'Range: ' . $_SERVER['HTTP_RANGE'];
    }
    $headers_to_send[] = 'User-Agent: LitrexOfficialApp/1.0';

    $ch = curl_init();
    curl_setopt($ch, CURLOPT_URL, $remote_url);
    curl_setopt($ch, CURLOPT_HTTPHEADER, $headers_to_send);
    curl_setopt($ch, CURLOPT_FOLLOWLOCATION, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 60);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, false); // Birbaşa çıxışa axıt (Stream)
    
    curl_setopt($ch, CURLOPT_HEADERFUNCTION, function($curl, $header) use ($raw_fn) {
        $len = strlen($header);
        $header_clean = trim($header);
        if (empty($header_clean)) return $len;
        
        // Status kodunu ötür (HTTP 200 OK və ya HTTP 206 Partial Content)
        if (preg_match('#^HTTP/[\d\.]+\s+(\d+)#i', $header_clean, $m)) {
            http_response_code((int)$m[1]);
            return $len;
        }
        
        // Content-Disposition üçün qeyri-ASCII simvollardan azad təhlükəsiz başlıq
        if (stripos($header_clean, 'Content-Disposition:') === 0) {
            $safe_fn = preg_replace('/[^\x20-\x7E]/', '_', $raw_fn);
            if (empty($safe_fn)) $safe_fn = "book.pdf";
            header('Content-Disposition: inline; filename="' . $safe_fn . '"; filename*=UTF-8\'\'' . rawurlencode($raw_fn));
            return $len;
        }
        
        // PDF oxuyucusu üçün vacib başlıqlar
        $forward_prefixes = [
            'Content-Type:',
            'Content-Length:',
            'Content-Range:',
            'Accept-Ranges:',
            'Last-Modified:',
            'ETag:',
            'Cache-Control:'
        ];
        foreach ($forward_prefixes as $pfx) {
            if (stripos($header_clean, $pfx) === 0) {
                header($header_clean);
                break;
            }
        }
        
        return $len;
    });
    
    curl_exec($ch);
    curl_close($ch);
    exit;
}

// ==================== KATALOQ VƏ AXTARIŞ ƏMƏLİYYATLARI ====================

// Bütün pdf arxivini API-dən çəkir (2 dəqiqəlik yerli keşləmə ilə)
function fetchRemotePDFs() {
    global $remote_api;
    $cache_file = '/tmp/tgaddons_cache_pdfs.json';
    if (file_exists($cache_file) && (time() - filemtime($cache_file)) < 120) {
        $cached = file_get_contents($cache_file);
        $data = json_decode($cached, true);
        if (is_array($data) && !empty($data)) return $data;
    }
    
    $url = $remote_api . "/api/pdfs";
    $ch = curl_init();
    curl_setopt($ch, CURLOPT_URL, $url);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 15);
    $response = curl_exec($ch);
    curl_close($ch);
    
    if (!$response) return [];
    
    @file_put_contents($cache_file, $response);
    $data = json_decode($response, true);
    return is_array($data) ? $data : [];
}

$books_data = fetchRemotePDFs();

// Load authors database from pdfmonitor
$authors_db = [];
$authors_file = __DIR__ . '/../../pdfmonitor/authors.json';
if (file_exists($authors_file)) {
    $authors_db = json_decode(file_get_contents($authors_file), true) ?: [];
}

// YALNIZ Admin tərəfindən təsdiqlənmiş kitabları göstər
$approved_books = [];
foreach ($books_data as $entry) {
    if (!empty($entry['litrex_exists']) || !empty($entry['manual_litrex'])) {
        $approved_books[] = $entry;
    }
}
$books_data = $approved_books;

// Kateqoriya Xəritələnməsi
function mapPdfMonitorCategory($catName) {
    $catName = strtolower(trim($catName));
    switch ($catName) {
        case 'romantik':
            return ["id" => "1", "name" => "Romantik"];
        case 'korku-gerilim':
        case 'dedektifler':
            return ["id" => "4", "name" => "Korku-Gerilim"];
        case 'fantastik':
            return ["id" => "5", "name" => "Fantastik"];
        case 'asker kurgusu':
        case 'mahalle kurgusu':
        case 'gençlik':
            return ["id" => "9", "name" => "Gençlik"];
        default:
            return ["id" => "10", "name" => "Roman"];
    }
}

// PDF Monitor Kitabını Litrex formatına çevirir
function transformPdfBook($entry) {
    global $base_url, $remote_api, $authors_db;
    $id = $entry['id'];
    $filename = $entry['filename'];
    
    // Jeton və Premium təyinatı (0 jeton xətasının qarşısını almaq üçün default 50 jeton)
    $raw_coin = isset($entry['book_info']['coin_price']) ? (int)$entry['book_info']['coin_price'] : (isset($entry['coin_price']) ? (int)$entry['coin_price'] : 50);
    $coin_price = $raw_coin > 0 ? $raw_coin : 50;
    $is_vip = 0;
    
    if (!empty($entry['book_info'])) {
        $info = $entry['book_info'];
        $cat = mapPdfMonitorCategory($info['category'] ?? 'Roman');
        
        $cover = $base_url . '/banner.jpg';
        if (!empty($entry['litrex_cover'])) {
            $cover = $entry['litrex_cover'];
        } elseif (!empty($info['cover'])) {
            if (preg_match('/^https?:\/\//i', $info['cover']) && strpos($info['cover'], '159.195.71.32') === false) {
                $cover = $info['cover'];
            } else {
                $cover = $base_url . "/tgaddons_bridge.php?action=cover&filename=" . rawurlencode(basename($info['cover']));
            }
        }
        
        $channel = $entry['channel_name'] ?? 'TGAddons';
        $author_name_raw = $info['author'] ?? 'Naməlum Yazar';

        $author_image = $info['author_photo'] ?? ($info['author_info']['photo'] ?? '');
        $author_bio = $info['author_bio'] ?? ($info['author_info']['bio'] ?? '');

        if (isset($authors_db[$author_name_raw])) {
            if (empty($author_image) && !empty($authors_db[$author_name_raw]['photo'])) {
                $author_image = $authors_db[$author_name_raw]['photo'];
            }
            if (empty($author_bio) && !empty($authors_db[$author_name_raw]['bio'])) {
                $author_bio = $authors_db[$author_name_raw]['bio'];
            }
        }

        if (!empty($author_image) && !preg_match('/^http/i', $author_image)) {
            $author_image = rtrim($remote_api, '/') . '/' . ltrim($author_image, '/');
        }

        // $coin_price artıq yuxarıda təyin edilib

        return [
            "id" => "pdfmon_" . $id,
            "name" => $info['title'] ?? str_replace('.pdf', '', $filename),
            "category_id" => $cat['id'],
            "category_name" => $cat['name'],
            "author_name" => $author_name_raw . " \n(Eklenti: {$channel})",
            "author_image" => $author_image,
            "author_bio" => $author_bio,
            "logo" => $cover,
            "is_vip" => $is_vip,
            "is_premium" => "1",
            "coin_price" => $coin_price,
            "type" => "pdf",
            "file" => $base_url . "/tgaddons_bridge.php?action=read&id={$id}&filename=" . rawurlencode($filename),
            "description" => !empty($info['desc']) ? $info['desc'] : 'Bu kitab Telegram PDF Monitor tərəfindən avtomatik olaraq əlavə edilib.'
        ];
    } else {
        $clean_title = str_replace('.pdf', '', $filename);
        $clean_title = str_replace('.PDF', '', $clean_title);
        $clean_title = preg_replace('/-\s*\(zm\).*/i', '', $clean_title);
        $channel = $entry['channel_name'] ?? 'TGAddons';

        $cover = $base_url . '/banner.jpg';
        if (!empty($entry['litrex_cover'])) {
            $cover = $entry['litrex_cover'];
        }

        // $coin_price artıq yuxarıda təyin edilib

        return [
            "id" => "pdfmon_" . $id,
            "name" => trim($clean_title),
            "category_id" => "10",
            "category_name" => "Roman",
            "author_name" => "Naməlum Yazar \n(Eklenti: {$channel})",
            "logo" => $cover,
            "is_vip" => $is_vip,
            "is_premium" => "1",
            "coin_price" => $coin_price,
            "type" => "pdf",
            "file" => $base_url . "/tgaddons_bridge.php?action=read&id={$id}&filename=" . rawurlencode($filename),
            "description" => 'Bu kitab Telegram PDF Monitor vasitəsilə tətbiqə integurasiya olunub.'
        ];
    }
}

// ==================== DASHBOARD ====================
if ($action === 'dashboard') {
    header('Content-Type: application/json; charset=utf-8');
    
    // Ən yeni kitablar ən başda: Əlavə olunma tarixinə görə (litrex_added_date DESC / date DESC / id DESC)
    usort($books_data, function($a, $b) {
        $dateA = $a['litrex_added_date'] ?? $a['date'] ?? "";
        $dateB = $b['litrex_added_date'] ?? $b['date'] ?? "";
        
        if ($dateA && $dateB && $dateA !== $dateB) {
            return strcmp($dateB, $dateA);
        }
        if ($dateA && !$dateB) return -1;
        if (!$dateA && $dateB) return 1;
        
        $idA = (int)($a['id'] ?? 0);
        $idB = (int)($b['id'] ?? 0);
        return $idB - $idA;
    });

    $processed_books = [];
    foreach ($books_data as $entry) {
        $processed_books[] = transformPdfBook($entry);
    }
    
    $latest = array_slice($processed_books, 0, 40);
    $popular = array_slice($processed_books, 40, 20);
    $featured = array_slice($processed_books, 60, 20);
    
    $daily_ad_limit = 15;
    $cfg_ch = curl_init();
    curl_setopt($cfg_ch, CURLOPT_URL, "http://159.195.71.32/api/coins/app-settings.php");
    curl_setopt($cfg_ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($cfg_ch, CURLOPT_TIMEOUT, 5);
    $cfg_resp = curl_exec($cfg_ch);
    curl_close($cfg_ch);
    if ($cfg_resp) {
        $cfg_arr = json_decode($cfg_resp, true);
        if (isset($cfg_arr['daily_ad_limit'])) {
            $daily_ad_limit = (int)$cfg_arr['daily_ad_limit'];
        }
    }

    $response = [
        "banner" => [
            [
                "id" => "1",
                "thumb" => $base_url . "/banner.jpg",
                "url" => "https://t.me/olibrary_bot",
                "title" => "OLibrary Telegram Eklentisi"
            ]
        ],
        "latest_book" => $latest,
        "popular_book" => $popular,
        "featured_book" => $featured,
        "appconfiguration" => [
            "facebook" => "",
            "instagram" => "",
            "twitter" => "",
            "whatsapp" => "",
            "privacy_policy" => $base_url . "/privacy.html",
            "terms_condition" => $base_url . "/terms.html",
            "contact_us" => "admin@olibrary.space",
            "about_us" => "Telegram Bot Addon",
            "copyright" => "© 2026 TGAddons",
            "coin_welcome_bonus" => 10,
            "coin_unlock_duration" => 24,
            "ad_reward_coins" => 5,
            "pdf_ad_page_interval" => 5,
            "min_app_version_code" => 1,
            "play_store_url" => "",
            "allow_screenshot" => 1,
            "daily_ad_limit" => $daily_ad_limit
        ]
    ];

    echo json_encode($response, JSON_UNESCAPED_UNICODE);
    exit;
}

// ==================== AXTARIŞ ====================
if ($action === 'search') {
    header('Content-Type: application/json; charset=utf-8');
    $q = $_GET['q'] ?? '';
    $q = preg_replace('/\s*\(Eklenti:.*?\)/i', '', $q);
    $q = mb_strtolower(trim($q), 'UTF-8');
    
    $matches = [];
    foreach ($books_data as $entry) {
        $id = $entry['id'];
        $full_id = "pdfmon_" . $id;
        $title = $entry['book_info']['title'] ?? $entry['filename'];
        $author = $entry['book_info']['author'] ?? '';
        $desc = $entry['book_info']['desc'] ?? '';
        
        $title_lower = mb_strtolower($title, 'UTF-8');
        $author_lower = mb_strtolower($author, 'UTF-8');
        $desc_lower = mb_strtolower($desc, 'UTF-8');
        
        if (empty($q) || 
            mb_strpos($title_lower, $q, 0, 'UTF-8') !== false || 
            mb_strpos($author_lower, $q, 0, 'UTF-8') !== false || 
            mb_strpos($desc_lower, $q, 0, 'UTF-8') !== false ||
            $q === mb_strtolower($full_id, 'UTF-8') ||
            $q === (string)$id) {
            
            $matches[] = transformPdfBook($entry);
        }
    }
    
    echo json_encode(["data" => array_slice($matches, 0, 50)], JSON_UNESCAPED_UNICODE);
    exit;
}

// ==================== KATEGORİ ====================
if ($action === 'category') {
    header('Content-Type: application/json; charset=utf-8');
    $catId = $_GET['cat_id'] ?? '';
    
    $matches = [];
    foreach ($books_data as $entry) {
        $book = transformPdfBook($entry);
        if ($book['category_id'] === $catId) {
            $matches[] = $book;
        }
    }
    
    echo json_encode(["data" => array_slice($matches, 0, 50)], JSON_UNESCAPED_UNICODE);
    exit;
}

header('Content-Type: application/json; charset=utf-8');
echo json_encode(["error" => "Geçersiz işlem"]);
?>
