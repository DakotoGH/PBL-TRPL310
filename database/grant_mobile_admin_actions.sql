-- Run this as a MySQL administrator after the works and notifications tables exist.
-- The API still checks the Firebase user's role before allowing a permanent delete.
GRANT SELECT ON `virtual_exhibition`.`users` TO 'vex_catalog'@'localhost';
GRANT SELECT, DELETE ON `virtual_exhibition`.`works` TO 'vex_catalog'@'localhost';
GRANT SELECT, INSERT ON `virtual_exhibition`.`notifications` TO 'vex_catalog'@'localhost';
