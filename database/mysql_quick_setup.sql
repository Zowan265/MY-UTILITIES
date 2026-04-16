-- ============================================
-- My Utilities - Quick MySQL Setup
-- ============================================
-- Minimal setup for quick deployment
-- Run: mysql -h hostname -u root -p < mysql_quick_setup.sql
-- ============================================

-- Create database
CREATE DATABASE IF NOT EXISTS my_utilities 
    CHARACTER SET utf8mb4 
    COLLATE utf8mb4_unicode_ci;

USE my_utilities;

-- Create application user
CREATE USER IF NOT EXISTS 'myutilities_app'@'%' IDENTIFIED BY 'CHANGE_THIS_PASSWORD';
GRANT ALL PRIVILEGES ON my_utilities.* TO 'myutilities_app'@'%';
FLUSH PRIVILEGES;

-- Now run the full schema
SOURCE mysql_schema.sql;

-- Verify tables created
SHOW TABLES;

-- Show row counts
SELECT 'users' as table_name, COUNT(*) as row_count FROM users
UNION SELECT 'providers', COUNT(*) FROM providers
UNION SELECT 'tv_packages', COUNT(*) FROM tv_packages
UNION SELECT 'transactions', COUNT(*) FROM transactions;
