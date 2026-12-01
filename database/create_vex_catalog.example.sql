-- Optional: create the least-privilege read-only account used by backend_api.
-- Replace the example password before running this file in MySQL/phpMyAdmin.
-- If this account already exists, do not reset its password unless you intend to.
CREATE USER IF NOT EXISTS 'vex_catalog'@'localhost'
  IDENTIFIED BY 'CHANGE_THIS_TO_A_STRONG_LOCAL_PASSWORD';

-- Run database/v_app_home_works.sql after this file to grant SELECT on the view.
