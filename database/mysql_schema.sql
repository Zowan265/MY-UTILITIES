-- ============================================
-- My Utilities - MySQL Database Schema
-- Production-Ready for Cloud Hosting
-- ============================================
-- 
-- Compatible with:
--   - AWS RDS MySQL/Aurora
--   - Google Cloud SQL
--   - Azure Database for MySQL
--   - PlanetScale
--   - DigitalOcean Managed MySQL
--   - Railway MySQL
--   - Self-hosted MySQL 8.0+
--
-- Usage:
--   mysql -h hostname -u username -p database_name < mysql_schema.sql
--
-- ============================================

-- Set character set for full Unicode support (emoji, special chars)
SET NAMES utf8mb4;
SET CHARACTER SET utf8mb4;
SET collation_connection = 'utf8mb4_unicode_ci';

-- Set timezone to UTC for consistency
SET time_zone = '+00:00';

-- ============================================
-- DATABASE CONFIGURATION
-- ============================================
-- Uncomment if creating database from scratch:
-- CREATE DATABASE IF NOT EXISTS my_utilities 
--     CHARACTER SET utf8mb4 
--     COLLATE utf8mb4_unicode_ci;
-- USE my_utilities;

-- ============================================
-- DROP EXISTING TABLES (for fresh install)
-- ============================================
-- Uncomment to reset database:
-- SET FOREIGN_KEY_CHECKS = 0;
-- DROP TABLE IF EXISTS webhook_logs;
-- DROP TABLE IF EXISTS otp_codes;
-- DROP TABLE IF EXISTS notification_settings;
-- DROP TABLE IF EXISTS notifications;
-- DROP TABLE IF EXISTS subscriptions;
-- DROP TABLE IF EXISTS meters;
-- DROP TABLE IF EXISTS saved_accounts;
-- DROP TABLE IF EXISTS transactions;
-- DROP TABLE IF EXISTS location_tags;
-- DROP TABLE IF EXISTS provider_locations;
-- DROP TABLE IF EXISTS tv_packages;
-- DROP TABLE IF EXISTS providers;
-- DROP TABLE IF EXISTS user_sessions;
-- DROP TABLE IF EXISTS users;
-- SET FOREIGN_KEY_CHECKS = 1;

-- ============================================
-- USERS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS users (
    id VARCHAR(36) PRIMARY KEY,
    phone VARCHAR(20) NOT NULL,
    email VARCHAR(255),
    full_name VARCHAR(255) NOT NULL,
    pin_hash VARCHAR(255) NOT NULL,
    is_admin BOOLEAN DEFAULT FALSE,
    is_verified BOOLEAN DEFAULT FALSE,
    language VARCHAR(10) DEFAULT 'en',
    theme VARCHAR(20) DEFAULT 'system',
    email_notifications BOOLEAN DEFAULT TRUE,
    sms_notifications BOOLEAN DEFAULT TRUE,
    biometrics_enabled BOOLEAN DEFAULT FALSE,
    last_login_at TIMESTAMP NULL,
    login_attempts INT DEFAULT 0,
    locked_until TIMESTAMP NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_phone (phone),
    UNIQUE KEY uk_email (email),
    INDEX idx_phone (phone),
    INDEX idx_email (email),
    INDEX idx_created_at (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- USER SESSIONS TABLE (for multi-device support)
-- ============================================
CREATE TABLE IF NOT EXISTS user_sessions (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    token_hash VARCHAR(255) NOT NULL,
    device_name VARCHAR(255),
    device_type VARCHAR(50),
    ip_address VARCHAR(45),
    user_agent TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    expires_at TIMESTAMP NOT NULL,
    last_used_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user_id (user_id),
    INDEX idx_token_hash (token_hash),
    INDEX idx_expires_at (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- PROVIDERS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS providers (
    id VARCHAR(36) PRIMARY KEY,
    code VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    type ENUM('electricity', 'water', 'tv', 'internet', 'tax', 'insurance') NOT NULL,
    icon VARCHAR(50),
    color VARCHAR(20),
    logo_url VARCHAR(500),
    description TEXT,
    account_label VARCHAR(100) DEFAULT 'Account Number',
    account_pattern VARCHAR(100),
    is_active BOOLEAN DEFAULT TRUE,
    paychangu_biller_id VARCHAR(100),
    validation_required BOOLEAN DEFAULT FALSE,
    min_amount DECIMAL(12, 2) DEFAULT 100.00,
    max_amount DECIMAL(12, 2) DEFAULT 1000000.00,
    sort_order INT DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_code (code),
    INDEX idx_code (code),
    INDEX idx_type (type),
    INDEX idx_active (is_active),
    INDEX idx_sort (sort_order)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- TV PACKAGES TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS tv_packages (
    id VARCHAR(36) PRIMARY KEY,
    provider_code VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    price DECIMAL(12, 2) NOT NULL,
    duration_days INT DEFAULT 30,
    channels INT,
    description TEXT,
    features JSON,
    is_popular BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE,
    sort_order INT DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (provider_code) REFERENCES providers(code) ON DELETE CASCADE ON UPDATE CASCADE,
    INDEX idx_provider (provider_code),
    INDEX idx_active (is_active),
    INDEX idx_sort (sort_order)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- PROVIDER LOCATIONS TABLE (Official offices)
-- ============================================
CREATE TABLE IF NOT EXISTS provider_locations (
    id VARCHAR(36) PRIMARY KEY,
    provider_code VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    address TEXT,
    city VARCHAR(100),
    region VARCHAR(100),
    latitude DECIMAL(10, 8),
    longitude DECIMAL(11, 8),
    phone VARCHAR(50),
    operating_hours VARCHAR(255),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (provider_code) REFERENCES providers(code) ON DELETE CASCADE ON UPDATE CASCADE,
    INDEX idx_provider (provider_code),
    INDEX idx_location (latitude, longitude)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- USER LOCATION TAGS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS location_tags (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    name VARCHAR(255) NOT NULL,
    type ENUM('home', 'office', 'waterboard', 'escom', 'custom') DEFAULT 'custom',
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    address TEXT,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user (user_id),
    INDEX idx_type (type),
    INDEX idx_location (latitude, longitude)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- TRANSACTIONS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS transactions (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    customer_name VARCHAR(255),
    amount DECIMAL(12, 2) NOT NULL,
    fee DECIMAL(12, 2) DEFAULT 0.00,
    total_amount DECIMAL(12, 2) GENERATED ALWAYS AS (amount + fee) STORED,
    currency VARCHAR(3) DEFAULT 'MWK',
    status ENUM('pending', 'processing', 'completed', 'failed', 'cancelled', 'refunded') DEFAULT 'pending',
    reference VARCHAR(100) NOT NULL,
    token VARCHAR(100),
    token_units DECIMAL(10, 2),
    package_name VARCHAR(255),
    location_name VARCHAR(255),
    payment_method VARCHAR(50) DEFAULT 'paychangu',
    paychangu_tx_ref VARCHAR(100),
    paychangu_checkout_url TEXT,
    demo_mode BOOLEAN DEFAULT FALSE,
    receipt_number VARCHAR(50),
    receipt_url VARCHAR(500),
    expires_at TIMESTAMP NULL,
    completed_at TIMESTAMP NULL,
    failed_reason TEXT,
    metadata JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY uk_reference (reference),
    INDEX idx_user (user_id),
    INDEX idx_reference (reference),
    INDEX idx_status (status),
    INDEX idx_provider (provider_code),
    INDEX idx_created (created_at),
    INDEX idx_user_status (user_id, status),
    INDEX idx_user_created (user_id, created_at DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- SAVED ACCOUNTS (METERS) TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS saved_accounts (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    customer_name VARCHAR(255),
    nickname VARCHAR(255),
    location_name VARCHAR(255),
    is_default BOOLEAN DEFAULT FALSE,
    auto_saved BOOLEAN DEFAULT FALSE,
    last_used_at TIMESTAMP NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY uk_user_provider_account (user_id, provider_code, account_number),
    INDEX idx_user (user_id),
    INDEX idx_provider (provider_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- METERS (FOR MONITORING) TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS meters (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    meter_number VARCHAR(100) NOT NULL,
    customer_name VARCHAR(255),
    nickname VARCHAR(255),
    current_balance DECIMAL(12, 2) DEFAULT 0,
    low_balance_threshold DECIMAL(12, 2) DEFAULT 100,
    last_reading DECIMAL(12, 2),
    last_reading_date TIMESTAMP NULL,
    average_daily_usage DECIMAL(10, 2),
    alert_enabled BOOLEAN DEFAULT TRUE,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY uk_user_meter (user_id, provider_code, meter_number),
    INDEX idx_user (user_id),
    INDEX idx_balance (current_balance)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- SUBSCRIPTIONS (TV/INTERNET) TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS subscriptions (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    customer_name VARCHAR(255),
    package_id VARCHAR(36),
    package_name VARCHAR(255),
    amount DECIMAL(12, 2),
    status ENUM('active', 'expiring', 'expired', 'cancelled') DEFAULT 'active',
    start_date TIMESTAMP NULL,
    expires_at TIMESTAMP NULL,
    auto_renew BOOLEAN DEFAULT FALSE,
    reminder_days INT DEFAULT 3,
    last_reminder_sent TIMESTAMP NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY uk_user_subscription (user_id, provider_code, account_number),
    INDEX idx_user (user_id),
    INDEX idx_expires (expires_at),
    INDEX idx_status (status),
    INDEX idx_expiring (status, expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- NOTIFICATIONS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS notifications (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    title VARCHAR(255) NOT NULL,
    message TEXT NOT NULL,
    type ENUM('info', 'success', 'warning', 'error', 'payment', 'subscription', 'promo') DEFAULT 'info',
    action_url VARCHAR(500),
    action_text VARCHAR(100),
    is_read BOOLEAN DEFAULT FALSE,
    read_at TIMESTAMP NULL,
    data JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user (user_id),
    INDEX idx_read (is_read),
    INDEX idx_type (type),
    INDEX idx_created (created_at),
    INDEX idx_user_unread (user_id, is_read, created_at DESC)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- NOTIFICATION SETTINGS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS notification_settings (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    payment_alerts BOOLEAN DEFAULT TRUE,
    subscription_reminders BOOLEAN DEFAULT TRUE,
    low_balance_alerts BOOLEAN DEFAULT TRUE,
    promotional BOOLEAN DEFAULT FALSE,
    email_enabled BOOLEAN DEFAULT TRUE,
    sms_enabled BOOLEAN DEFAULT TRUE,
    push_enabled BOOLEAN DEFAULT TRUE,
    quiet_hours_start TIME NULL,
    quiet_hours_end TIME NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY uk_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- OTP CODES TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS otp_codes (
    id VARCHAR(36) PRIMARY KEY,
    identifier VARCHAR(255) NOT NULL,
    code VARCHAR(10) NOT NULL,
    purpose ENUM('registration', 'login', 'reset_pin', 'verify_email', 'verify_phone') NOT NULL,
    is_used BOOLEAN DEFAULT FALSE,
    attempts INT DEFAULT 0,
    max_attempts INT DEFAULT 3,
    expires_at TIMESTAMP NOT NULL,
    used_at TIMESTAMP NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_identifier (identifier),
    INDEX idx_expires (expires_at),
    INDEX idx_identifier_purpose (identifier, purpose, is_used)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- WEBHOOK LOGS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS webhook_logs (
    id VARCHAR(36) PRIMARY KEY,
    source VARCHAR(50) DEFAULT 'paychangu',
    event_type VARCHAR(100),
    reference VARCHAR(100),
    status VARCHAR(50),
    payload JSON,
    headers JSON,
    ip_address VARCHAR(45),
    processed BOOLEAN DEFAULT FALSE,
    processed_at TIMESTAMP NULL,
    error_message TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_reference (reference),
    INDEX idx_source (source),
    INDEX idx_created (created_at),
    INDEX idx_processed (processed)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- AUDIT LOG TABLE (for compliance)
-- ============================================
CREATE TABLE IF NOT EXISTS audit_logs (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36),
    action VARCHAR(100) NOT NULL,
    entity_type VARCHAR(50),
    entity_id VARCHAR(36),
    old_values JSON,
    new_values JSON,
    ip_address VARCHAR(45),
    user_agent TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_user (user_id),
    INDEX idx_action (action),
    INDEX idx_entity (entity_type, entity_id),
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- APP SETTINGS TABLE (for admin configuration)
-- ============================================
CREATE TABLE IF NOT EXISTS app_settings (
    id VARCHAR(36) PRIMARY KEY,
    setting_key VARCHAR(100) NOT NULL,
    setting_value TEXT,
    setting_type ENUM('string', 'number', 'boolean', 'json') DEFAULT 'string',
    description TEXT,
    is_public BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_key (setting_key),
    INDEX idx_public (is_public)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- SEED DATA - PROVIDERS
-- ============================================
INSERT INTO providers (id, code, name, type, icon, color, description, account_label, paychangu_biller_id, validation_required, sort_order) VALUES
    (UUID(), 'ESCOM', 'ESCOM', 'electricity', 'Zap', '#EAB308', 'Electricity Company of Malawi - Prepaid and Postpaid electricity tokens', 'Meter Number', 'escom', TRUE, 1),
    (UUID(), 'LWB', 'Lilongwe Water Board', 'water', 'Droplets', '#06B6D4', 'Lilongwe Water Board - Water bill payments', 'Account Number', 'llwb', TRUE, 2),
    (UUID(), 'BWB', 'Blantyre Water Board', 'water', 'Droplets', '#0EA5E9', 'Blantyre Water Board - Water bill payments', 'Account Number', 'blwb', TRUE, 3),
    (UUID(), 'NRWB', 'Northern Region Water Board', 'water', 'Droplets', '#14B8A6', 'Northern Region Water Board - Water bill payments', 'Account Number', 'nrwb', TRUE, 4),
    (UUID(), 'SRWB', 'Southern Region Water Board', 'water', 'Droplets', '#22D3EE', 'Southern Region Water Board - Water bill payments', 'Account Number', 'srwb', TRUE, 5),
    (UUID(), 'CRWB', 'Central Region Water Board', 'water', 'Droplets', '#67E8F9', 'Central Region Water Board - Water bill payments', 'Account Number', 'crwb', TRUE, 6),
    (UUID(), 'DSTV', 'DStv', 'tv', 'Tv', '#3B82F6', 'Digital Satellite Television - Premium TV subscriptions', 'Smart Card Number', NULL, FALSE, 7),
    (UUID(), 'GOTV', 'GOtv', 'tv', 'Tv', '#8B5CF6', 'GOtv Malawi - Affordable TV packages', 'IUC Number', NULL, FALSE, 8),
    (UUID(), 'STARTIMES', 'StarTimes', 'tv', 'Tv', '#F97316', 'StarTimes - Digital TV subscriptions', 'Smart Card Number', NULL, FALSE, 9),
    (UUID(), 'MRA', 'Malawi Revenue Authority', 'tax', 'Receipt', '#8B5CF6', 'Malawi Revenue Authority - Tax payments via TPIN', 'TPIN', 'mra', TRUE, 10)
ON DUPLICATE KEY UPDATE 
    name = VALUES(name),
    description = VALUES(description),
    sort_order = VALUES(sort_order);

-- ============================================
-- SEED DATA - TV PACKAGES (DStv)
-- ============================================
INSERT INTO tv_packages (id, provider_code, name, price, duration_days, channels, description, is_popular, sort_order) VALUES
    (UUID(), 'DSTV', 'DStv Premium', 89000, 30, 200, 'All channels including SuperSport, M-Net Movies, and international news', FALSE, 1),
    (UUID(), 'DSTV', 'DStv Compact Plus', 65000, 30, 155, 'Entertainment, sports highlights and movies', TRUE, 2),
    (UUID(), 'DSTV', 'DStv Compact', 45000, 30, 130, 'Entertainment and selected sports channels', TRUE, 3),
    (UUID(), 'DSTV', 'DStv Family', 28000, 30, 80, 'Family entertainment and kids channels', FALSE, 4),
    (UUID(), 'DSTV', 'DStv Access', 15000, 30, 45, 'Essential entertainment channels', FALSE, 5),
    (UUID(), 'DSTV', 'DStv Lite', 8500, 30, 25, 'Basic entertainment package', FALSE, 6)
ON DUPLICATE KEY UPDATE 
    price = VALUES(price),
    channels = VALUES(channels);

-- ============================================
-- SEED DATA - TV PACKAGES (GOtv)
-- ============================================
INSERT INTO tv_packages (id, provider_code, name, price, duration_days, channels, description, is_popular, sort_order) VALUES
    (UUID(), 'GOTV', 'GOtv Supa+', 28000, 30, 85, 'Premium GOtv with sports and movies', FALSE, 1),
    (UUID(), 'GOTV', 'GOtv Supa', 22000, 30, 75, 'Great entertainment and sports', TRUE, 2),
    (UUID(), 'GOTV', 'GOtv Max', 18000, 30, 55, 'Sports and entertainment mix', TRUE, 3),
    (UUID(), 'GOTV', 'GOtv Plus', 12000, 30, 40, 'Entertainment package', FALSE, 4),
    (UUID(), 'GOTV', 'GOtv Value', 8000, 30, 25, 'Value entertainment', FALSE, 5),
    (UUID(), 'GOTV', 'GOtv Lite', 5000, 30, 15, 'Basic channels', FALSE, 6)
ON DUPLICATE KEY UPDATE 
    price = VALUES(price),
    channels = VALUES(channels);

-- ============================================
-- SEED DATA - TV PACKAGES (StarTimes)
-- ============================================
INSERT INTO tv_packages (id, provider_code, name, price, duration_days, channels, description, is_popular, sort_order) VALUES
    (UUID(), 'STARTIMES', 'StarTimes Super', 20000, 30, 100, 'Premium entertainment and sports', FALSE, 1),
    (UUID(), 'STARTIMES', 'StarTimes Classic', 12000, 30, 70, 'Classic entertainment package', TRUE, 2),
    (UUID(), 'STARTIMES', 'StarTimes Smart', 8000, 30, 50, 'Smart entertainment choice', FALSE, 3),
    (UUID(), 'STARTIMES', 'StarTimes Basic', 4000, 30, 30, 'Basic channels', FALSE, 4),
    (UUID(), 'STARTIMES', 'StarTimes Nova', 2500, 30, 15, 'Entry level package', FALSE, 5)
ON DUPLICATE KEY UPDATE 
    price = VALUES(price),
    channels = VALUES(channels);

-- ============================================
-- SEED DATA - PROVIDER LOCATIONS
-- ============================================
INSERT INTO provider_locations (id, provider_code, name, address, city, region, latitude, longitude, phone, operating_hours) VALUES
    (UUID(), 'ESCOM', 'ESCOM Head Office', 'Electricity House, Haile Selassie Road', 'Blantyre', 'Southern', -15.7861, 35.0058, '+265 1 822 000', 'Mon-Fri: 7:30AM-5:00PM'),
    (UUID(), 'ESCOM', 'ESCOM Lilongwe Office', 'Area 3, Capital City', 'Lilongwe', 'Central', -13.9626, 33.7741, '+265 1 774 000', 'Mon-Fri: 7:30AM-5:00PM'),
    (UUID(), 'LWB', 'Lilongwe Water Board HQ', 'Off Likuni Road, Area 3', 'Lilongwe', 'Central', -13.9831, 33.7870, '+265 1 750 366', 'Mon-Fri: 7:30AM-5:00PM'),
    (UUID(), 'BWB', 'Blantyre Water Board HQ', 'Blantyre', 'Blantyre', 'Southern', -15.7667, 35.0168, '+265 1 871 946', 'Mon-Fri: 7:30AM-5:00PM')
ON DUPLICATE KEY UPDATE 
    address = VALUES(address),
    phone = VALUES(phone);

-- ============================================
-- SEED DATA - ADMIN USER
-- ============================================
-- Note: PIN hash should be generated by your application
-- This is a placeholder hash for PIN '7575'
INSERT INTO users (id, phone, email, full_name, pin_hash, is_admin, is_verified, language) VALUES
    (UUID(), '+265984664723', 'info.utilities.mw@gmail.com', 'Bilal Luwemba', '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/X4.VttxMQJ/KXZX4', TRUE, TRUE, 'en')
ON DUPLICATE KEY UPDATE 
    is_admin = TRUE,
    full_name = VALUES(full_name);

-- ============================================
-- SEED DATA - APP SETTINGS
-- ============================================
INSERT INTO app_settings (id, setting_key, setting_value, setting_type, description, is_public) VALUES
    (UUID(), 'app_name', 'My Utilities', 'string', 'Application name', TRUE),
    (UUID(), 'app_version', '1.0.0', 'string', 'Current app version', TRUE),
    (UUID(), 'currency', 'MWK', 'string', 'Default currency', TRUE),
    (UUID(), 'currency_symbol', 'MK', 'string', 'Currency symbol', TRUE),
    (UUID(), 'min_transaction_amount', '100', 'number', 'Minimum transaction amount', TRUE),
    (UUID(), 'max_transaction_amount', '1000000', 'number', 'Maximum transaction amount', TRUE),
    (UUID(), 'demo_mode', 'false', 'boolean', 'Enable demo mode for testing', FALSE),
    (UUID(), 'paychangu_enabled', 'true', 'boolean', 'Enable PayChangu payments', FALSE),
    (UUID(), 'subscription_reminder_days', '3', 'number', 'Days before expiry to send reminder', FALSE),
    (UUID(), 'otp_expiry_minutes', '10', 'number', 'OTP expiration time in minutes', FALSE),
    (UUID(), 'max_login_attempts', '5', 'number', 'Max failed login attempts before lockout', FALSE),
    (UUID(), 'lockout_duration_minutes', '30', 'number', 'Account lockout duration', FALSE)
ON DUPLICATE KEY UPDATE 
    setting_value = VALUES(setting_value);

-- ============================================
-- VIEWS FOR REPORTING
-- ============================================

-- Daily transaction summary
CREATE OR REPLACE VIEW v_daily_transactions AS
SELECT 
    DATE(created_at) as transaction_date,
    provider_code,
    COUNT(*) as total_count,
    SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) as success_count,
    SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END) as failed_count,
    SUM(CASE WHEN status = 'completed' THEN amount ELSE 0 END) as total_amount,
    AVG(CASE WHEN status = 'completed' THEN amount ELSE NULL END) as avg_amount
FROM transactions
GROUP BY DATE(created_at), provider_code;

-- User activity summary
CREATE OR REPLACE VIEW v_user_summary AS
SELECT 
    u.id as user_id,
    u.full_name,
    u.phone,
    u.email,
    u.created_at as registered_at,
    u.last_login_at,
    COUNT(DISTINCT t.id) as total_transactions,
    SUM(CASE WHEN t.status = 'completed' THEN t.amount ELSE 0 END) as total_spent,
    COUNT(DISTINCT sa.id) as saved_accounts_count,
    COUNT(DISTINCT s.id) as active_subscriptions
FROM users u
LEFT JOIN transactions t ON u.id = t.user_id
LEFT JOIN saved_accounts sa ON u.id = sa.user_id
LEFT JOIN subscriptions s ON u.id = s.user_id AND s.status = 'active'
GROUP BY u.id, u.full_name, u.phone, u.email, u.created_at, u.last_login_at;

-- Expiring subscriptions view
CREATE OR REPLACE VIEW v_expiring_subscriptions AS
SELECT 
    s.*,
    u.full_name,
    u.phone,
    u.email,
    DATEDIFF(s.expires_at, NOW()) as days_remaining
FROM subscriptions s
JOIN users u ON s.user_id = u.id
WHERE s.status = 'active' 
    AND s.expires_at IS NOT NULL 
    AND s.expires_at <= DATE_ADD(NOW(), INTERVAL 7 DAY);

-- Provider performance view
CREATE OR REPLACE VIEW v_provider_performance AS
SELECT 
    p.code,
    p.name,
    p.type,
    COUNT(t.id) as total_transactions,
    SUM(CASE WHEN t.status = 'completed' THEN 1 ELSE 0 END) as successful,
    SUM(CASE WHEN t.status = 'failed' THEN 1 ELSE 0 END) as failed,
    ROUND(SUM(CASE WHEN t.status = 'completed' THEN 1 ELSE 0 END) * 100.0 / NULLIF(COUNT(t.id), 0), 2) as success_rate,
    SUM(CASE WHEN t.status = 'completed' THEN t.amount ELSE 0 END) as total_revenue
FROM providers p
LEFT JOIN transactions t ON p.code = t.provider_code
GROUP BY p.code, p.name, p.type;

-- ============================================
-- STORED PROCEDURES
-- ============================================

-- Cleanup expired OTPs
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS sp_cleanup_expired_otps()
BEGIN
    DELETE FROM otp_codes WHERE expires_at < NOW() AND is_used = FALSE;
END //
DELIMITER ;

-- Cleanup old webhook logs (keep 90 days)
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS sp_cleanup_old_webhooks()
BEGIN
    DELETE FROM webhook_logs WHERE created_at < DATE_SUB(NOW(), INTERVAL 90 DAY);
END //
DELIMITER ;

-- Update subscription statuses
DELIMITER //
CREATE PROCEDURE IF NOT EXISTS sp_update_subscription_statuses()
BEGIN
    -- Mark as expiring (within 3 days)
    UPDATE subscriptions 
    SET status = 'expiring', updated_at = NOW()
    WHERE status = 'active' 
        AND expires_at IS NOT NULL 
        AND expires_at <= DATE_ADD(NOW(), INTERVAL 3 DAY)
        AND expires_at > NOW();
    
    -- Mark as expired
    UPDATE subscriptions 
    SET status = 'expired', updated_at = NOW()
    WHERE status IN ('active', 'expiring') 
        AND expires_at IS NOT NULL 
        AND expires_at <= NOW();
END //
DELIMITER ;

-- ============================================
-- EVENTS (for scheduled tasks)
-- ============================================
-- Note: Make sure event_scheduler is ON in MySQL config

-- Enable event scheduler (run as admin)
-- SET GLOBAL event_scheduler = ON;

-- Daily cleanup event
DELIMITER //
CREATE EVENT IF NOT EXISTS evt_daily_cleanup
ON SCHEDULE EVERY 1 DAY
STARTS (TIMESTAMP(CURRENT_DATE) + INTERVAL 1 DAY + INTERVAL 2 HOUR)
DO
BEGIN
    CALL sp_cleanup_expired_otps();
    CALL sp_cleanup_old_webhooks();
    CALL sp_update_subscription_statuses();
END //
DELIMITER ;

-- ============================================
-- GRANTS (for production security)
-- ============================================
-- Create application user with limited permissions:
-- 
-- CREATE USER 'myutilities_app'@'%' IDENTIFIED BY 'secure_password_here';
-- GRANT SELECT, INSERT, UPDATE, DELETE ON my_utilities.* TO 'myutilities_app'@'%';
-- GRANT EXECUTE ON PROCEDURE my_utilities.sp_cleanup_expired_otps TO 'myutilities_app'@'%';
-- GRANT EXECUTE ON PROCEDURE my_utilities.sp_cleanup_old_webhooks TO 'myutilities_app'@'%';
-- GRANT EXECUTE ON PROCEDURE my_utilities.sp_update_subscription_statuses TO 'myutilities_app'@'%';
-- FLUSH PRIVILEGES;

-- ============================================
-- END OF SCHEMA
-- ============================================
