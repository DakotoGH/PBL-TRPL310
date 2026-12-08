<?php

$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';

if ($path === '/api/works') {
    require __DIR__ . '/public/index.php';
    return true;
}

if ($path === '/api/admin/dashboard') {
    $GLOBALS['vex_admin_action'] = 'dashboard';
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if ($path === '/api/admin/booths') {
    $GLOBALS['vex_admin_action'] = 'create-booth';
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if (preg_match('#^/api/admin/booths/([a-z0-9_-]{1,64})$#i', $path, $matches)) {
    $GLOBALS['vex_admin_action'] = 'delete-booth';
    $GLOBALS['vex_admin_booth_key'] = $matches[1];
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if ($path === '/api/admin/login-ticket') {
    $GLOBALS['vex_admin_action'] = 'login-ticket';
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if ($path === '/api/admin/redeem-ticket') {
    $GLOBALS['vex_admin_action'] = 'redeem-ticket';
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if ($path === '/api/admin/logout') {
    $GLOBALS['vex_admin_action'] = 'logout';
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if (preg_match('#^/api/admin/works/(\d+)/approve$#', $path, $matches)) {
    $GLOBALS['vex_admin_action'] = 'approve';
    $GLOBALS['vex_admin_work_id'] = $matches[1];
    require __DIR__ . '/public/admin-api.php';
    return true;
}

if (preg_match('#^/api/works/(\d+)$#', $path, $matches)) {
    $GLOBALS['vex_work_id'] = $matches[1];
    require __DIR__ . '/public/work-delete.php';
    return true;
}

if ($path === '/api/me') {
    require __DIR__ . '/public/me.php';
    return true;
}

if ($path === '/api/notifications') {
    require __DIR__ . '/public/notifications.php';
    return true;
}

if ($path === '/api/tag-history') {
    require __DIR__ . '/public/tag-history.php';
    return true;
}

if ($path === '/api/media') {
    require __DIR__ . '/public/media.php';
    return true;
}

return false;
