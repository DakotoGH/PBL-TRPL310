<?php

// Copy this file to config.local.php and enter the local MySQL connection.
// Keep config.local.php out of Git; never put database credentials in Flutter.
return [
    'dsn' => 'mysql:host=localhost;dbname=virtual_exhibition;charset=utf8mb4',
    'username' => 'vex_catalog',
    'password' => 'REPLACE_WITH_YOUR_LOCAL_VEX_CATALOG_PASSWORD',
    // The Web API key from mobile_flutter/lib/firebase_options.dart.
    'firebase_web_api_key' => 'REPLACE_WITH_YOUR_FIREBASE_WEB_API_KEY',
];
