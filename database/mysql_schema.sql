-- ============================================
-- My Utilities - MySQL Database Schema
-- ============================================
-- Run this file to create all necessary tables
-- mysql -u your_user -p your_database < mysql_schema.sql
-- ============================================

-- Set character set
SET NAMES utf8mb4;
SET CHARACTER SET utf8mb4;

-- ============================================
-- USERS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS users (
    id VARCHAR(36) PRIMARY KEY,
    phone VARCHAR(20) UNIQUE NOT NULL,
    email VARCHAR(255) UNIQUE,
    full_name VARCHAR(255),
    pin_hash VARCHAR(255) NOT NULL,
    is_admin BOOLEAN DEFAULT FALSE,
    is_verified BOOLEAN DEFAULT FALSE,
    language VARCHAR(10) DEFAULT 'en',
    email_notifications BOOLEAN DEFAULT TRUE,
    biometrics_enabled BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_phone (phone),
    INDEX idx_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- PROVIDERS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS providers (
    id VARCHAR(36) PRIMARY KEY,
    code VARCHAR(50) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    type ENUM('electricity', 'water', 'tv', 'tax', 'insurance') NOT NULL,
    icon VARCHAR(50),
    color VARCHAR(20),
    description TEXT,
    account_label VARCHAR(100) DEFAULT 'Account Number',
    is_active BOOLEAN DEFAULT TRUE,
    paychangu_biller_id VARCHAR(100),
    validation_required BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_code (code),
    INDEX idx_type (type)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- TV PACKAGES TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS tv_packages (
    id VARCHAR(36) PRIMARY KEY,
    provider_code VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    price DECIMAL(12, 2) NOT NULL,
    channels INT,
    description TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (provider_code) REFERENCES providers(code) ON DELETE CASCADE,
    INDEX idx_provider (provider_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- PROVIDER LOCATIONS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS provider_locations (
    id VARCHAR(36) PRIMARY KEY,
    provider_code VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    latitude DECIMAL(10, 8),
    longitude DECIMAL(11, 8),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (provider_code) REFERENCES providers(code) ON DELETE CASCADE,
    INDEX idx_provider (provider_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- TRANSACTIONS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS transactions (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    amount DECIMAL(12, 2) NOT NULL,
    status ENUM('pending', 'success', 'failed', 'cancelled') DEFAULT 'pending',
    reference VARCHAR(100) UNIQUE NOT NULL,
    token VARCHAR(50),
    token_units DECIMAL(10, 2),
    package_name VARCHAR(255),
    location_name VARCHAR(255),
    payment_method VARCHAR(50) DEFAULT 'paychangu',
    paychangu_reference VARCHAR(100),
    demo_mode BOOLEAN DEFAULT FALSE,
    expires_at TIMESTAMP NULL,
    completed_at TIMESTAMP NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user (user_id),
    INDEX idx_reference (reference),
    INDEX idx_status (status),
    INDEX idx_provider (provider_code),
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- SAVED ACCOUNTS (METERS) TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS saved_accounts (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    nickname VARCHAR(255),
    location_name VARCHAR(255),
    auto_saved BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY unique_user_provider_account (user_id, provider_code, account_number),
    INDEX idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- NOTIFICATIONS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS notifications (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    title VARCHAR(255) NOT NULL,
    message TEXT NOT NULL,
    type VARCHAR(50) DEFAULT 'info',
    is_read BOOLEAN DEFAULT FALSE,
    data JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user (user_id),
    INDEX idx_read (is_read),
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- NOTIFICATION SETTINGS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS notification_settings (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) UNIQUE NOT NULL,
    payment_alerts BOOLEAN DEFAULT TRUE,
    subscription_reminders BOOLEAN DEFAULT TRUE,
    promotional BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- OTP CODES TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS otp_codes (
    id VARCHAR(36) PRIMARY KEY,
    identifier VARCHAR(255) NOT NULL,
    code VARCHAR(10) NOT NULL,
    purpose ENUM('registration', 'login', 'reset_pin', 'verify') NOT NULL,
    is_used BOOLEAN DEFAULT FALSE,
    expires_at TIMESTAMP NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_identifier (identifier),
    INDEX idx_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- WEBHOOK LOGS TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS webhook_logs (
    id VARCHAR(36) PRIMARY KEY,
    reference VARCHAR(100),
    payload JSON,
    source VARCHAR(50) DEFAULT 'paychangu',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_reference (reference),
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- METERS (FOR MONITORING) TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS meters (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    meter_number VARCHAR(100) NOT NULL,
    nickname VARCHAR(255),
    current_balance DECIMAL(12, 2) DEFAULT 0,
    last_reading DECIMAL(12, 2),
    last_reading_date TIMESTAMP NULL,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY unique_user_meter (user_id, provider_code, meter_number),
    INDEX idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- SUBSCRIPTIONS (TV) TABLE
-- ============================================
CREATE TABLE IF NOT EXISTS subscriptions (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    package_name VARCHAR(255),
    amount DECIMAL(12, 2),
    status ENUM('active', 'expired', 'cancelled') DEFAULT 'active',
    start_date TIMESTAMP NULL,
    expires_at TIMESTAMP NULL,
    auto_renew BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    UNIQUE KEY unique_user_subscription (user_id, provider_code, account_number),
    INDEX idx_user (user_id),
    INDEX idx_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================
-- SEED DATA - PROVIDERS
-- ============================================
INSERT INTO providers (id, code, name, type, icon, color, description, account_label, paychangu_biller_id, validation_required) VALUES
    (UUID(), 'ESCOM', 'ESCOM', 'electricity', 'Zap', '#EAB308', 'Electricity Company of Malawi', 'Meter Number', 'escom', TRUE),
    (UUID(), 'LWB', 'Lilongwe Water Board', 'water', 'Droplets', '#06B6D4', 'Lilongwe Water Board', 'Account Number', 'llwb', TRUE),
    (UUID(), 'BWB', 'Blantyre Water Board', 'water', 'Droplets', '#0EA5E9', 'Blantyre Water Board', 'Account Number', 'blwb', TRUE),
    (UUID(), 'NRWB', 'Northern Region Water Board', 'water', 'Droplets', '#14B8A6', 'Northern Region Water Board', 'Account Number', 'nrwb', TRUE),
    (UUID(), 'DSTV', 'DStv', 'tv', 'Tv', '#3B82F6', 'Digital Satellite Television', 'Smart Card Number', NULL, FALSE),
    (UUID(), 'GOTV', 'GOtv', 'tv', 'Tv', '#8B5CF6', 'GOtv Malawi', 'IUC Number', NULL, FALSE)
ON DUPLICATE KEY UPDATE name = VALUES(name);

-- ============================================
-- SEED DATA - TV PACKAGES (DStv)
-- ============================================
INSERT INTO tv_packages (id, provider_code, name, price, channels, description) VALUES
    (UUID(), 'DSTV', 'DStv Premium', 89000, 200, 'All channels including sports and movies'),
    (UUID(), 'DSTV', 'DStv Compact Plus', 65000, 155, 'Entertainment, sports and movies'),
    (UUID(), 'DSTV', 'DStv Compact', 45000, 130, 'Entertainment and selected sports'),
    (UUID(), 'DSTV', 'DStv Family', 28000, 80, 'Family entertainment'),
    (UUID(), 'DSTV', 'DStv Access', 15000, 45, 'Basic entertainment'),
    (UUID(), 'GOTV', 'GOtv Supa', 25000, 75, 'Premium GOtv package'),
    (UUID(), 'GOTV', 'GOtv Max', 18000, 55, 'Sports and entertainment'),
    (UUID(), 'GOTV', 'GOtv Plus', 12000, 40, 'Entertainment package'),
    (UUID(), 'GOTV', 'GOtv Value', 8000, 25, 'Value package'),
    (UUID(), 'GOTV', 'GOtv Lite', 5000, 15, 'Basic package')
ON DUPLICATE KEY UPDATE price = VALUES(price);

-- ============================================
-- SEED DATA - ADMIN USER (PIN: 7575)
-- ============================================
-- Note: PIN hash for '7575' using bcrypt
-- You may need to regenerate this hash with your application
INSERT INTO users (id, phone, email, full_name, pin_hash, is_admin, is_verified) VALUES
    (UUID(), '0984664723', 'admin@myutilities.mw', 'Bilal Luwemba', '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/X4.VL.q4KXZX4KXZX', TRUE, TRUE)
ON DUPLICATE KEY UPDATE is_admin = TRUE;

-- ============================================
-- CLEANUP - Delete expired OTP codes
-- ============================================
-- Run this periodically or set up an event
-- DELETE FROM otp_codes WHERE expires_at < NOW();

-- ============================================
-- VIEWS (Optional - for reporting)
-- ============================================

-- User transaction summary
CREATE OR REPLACE VIEW user_transaction_summary AS
SELECT 
    u.id as user_id,
    u.full_name,
    u.phone,
    COUNT(t.id) as total_transactions,
    SUM(CASE WHEN t.status = 'success' THEN t.amount ELSE 0 END) as total_spent,
    MAX(t.created_at) as last_transaction
FROM users u
LEFT JOIN transactions t ON u.id = t.user_id
GROUP BY u.id, u.full_name, u.phone;

-- Provider transaction summary
CREATE OR REPLACE VIEW provider_transaction_summary AS
SELECT 
    provider_code,
    COUNT(*) as total_transactions,
    SUM(CASE WHEN status = 'success' THEN amount ELSE 0 END) as total_revenue,
    SUM(CASE WHEN status = 'success' THEN 1 ELSE 0 END) as successful_transactions,
    SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END) as failed_transactions
FROM transactions
GROUP BY provider_code;

-- ============================================
-- INDEXES FOR PERFORMANCE
-- ============================================
-- Additional composite indexes for common queries

CREATE INDEX IF NOT EXISTS idx_transactions_user_status 
ON transactions(user_id, status);

CREATE INDEX IF NOT EXISTS idx_transactions_user_created 
ON transactions(user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_user_read_created 
ON notifications(user_id, is_read, created_at DESC);
