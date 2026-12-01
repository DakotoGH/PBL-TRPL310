<?php

$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';

if ($path === '/api/works') {
    require __DIR__ . '/public/index.php';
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
