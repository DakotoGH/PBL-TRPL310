<?php

declare(strict_types=1);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, OPTIONS');
header('Access-Control-Allow-Headers: Accept');
header('Cache-Control: public, max-age=3600');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') {
    header('Allow: GET, OPTIONS');
    http_response_code(405);
    exit;
}

$relativePath = str_replace('\\', '/', trim((string) ($_GET['path'] ?? '')));
$relativePath = ltrim($relativePath, '/');
if ($relativePath === '' || preg_match('#(^|/)\.\.?(/|$)#', $relativePath)) {
    http_response_code(404);
    exit;
}

$publicRoot = realpath(__DIR__);
$realFile = realpath($publicRoot . DIRECTORY_SEPARATOR . $relativePath);
$allowedRootPrefix = rtrim($publicRoot, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR;
$extension = strtolower(pathinfo($realFile ?: '', PATHINFO_EXTENSION));
$contentTypes = [
    'gif' => 'image/gif',
    'jpeg' => 'image/jpeg',
    'jpg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
];

if (
    $realFile === false
    || stripos($realFile, $allowedRootPrefix) !== 0
    || !is_file($realFile)
    || !isset($contentTypes[$extension])
) {
    http_response_code(404);
    exit;
}

header('Content-Type: ' . $contentTypes[$extension]);
header('Content-Length: ' . (string) filesize($realFile));
readfile($realFile);
