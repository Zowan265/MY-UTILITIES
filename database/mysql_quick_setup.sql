-- ============================================
-- My Utilities - MySQL Quick Setup
-- ============================================
-- Minimal setup for getting started quickly
-- mysql -u your_user -p your_database < mysql_quick_setup.sql
-- ============================================

SET NAMES utf8mb4;

-- Users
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
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Providers
CREATE TABLE IF NOT EXISTS providers (
    id VARCHAR(36) PRIMARY KEY,
    code VARCHAR(50) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    type VARCHAR(50) NOT NULL,
    icon VARCHAR(50),
    color VARCHAR(20),
    description TEXT,
    account_label VARCHAR(100) DEFAULT 'Account Number',
    is_active BOOLEAN DEFAULT TRUE,
    paychangu_biller_id VARCHAR(100),
    validation_required BOOLEAN DEFAULT FALSE,
    packages JSON,
    locations JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Transactions
CREATE TABLE IF NOT EXISTS transactions (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    amount DECIMAL(12, 2) NOT NULL,
    status VARCHAR(20) DEFAULT 'pending',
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
    INDEX idx_user (user_id),
    INDEX idx_reference (reference)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Saved Accounts (Meters)
CREATE TABLE IF NOT EXISTS saved_accounts (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    provider_code VARCHAR(50) NOT NULL,
    account_number VARCHAR(100) NOT NULL,
    nickname VARCHAR(255),
    location_name VARCHAR(255),
    auto_saved BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_user_provider_account (user_id, provider_code, account_number),
    INDEX idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Notifications
CREATE TABLE IF NOT EXISTS notifications (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) NOT NULL,
    title VARCHAR(255) NOT NULL,
    message TEXT NOT NULL,
    type VARCHAR(50) DEFAULT 'info',
    is_read BOOLEAN DEFAULT FALSE,
    data JSON,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Notification Settings
CREATE TABLE IF NOT EXISTS notification_settings (
    id VARCHAR(36) PRIMARY KEY,
    user_id VARCHAR(36) UNIQUE NOT NULL,
    payment_alerts BOOLEAN DEFAULT TRUE,
    subscription_reminders BOOLEAN DEFAULT TRUE,
    promotional BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- OTP Codes
CREATE TABLE IF NOT EXISTS otp_codes (
    id VARCHAR(36) PRIMARY KEY,
    identifier VARCHAR(255) NOT NULL,
    code VARCHAR(10) NOT NULL,
    purpose VARCHAR(50) NOT NULL,
    is_used BOOLEAN DEFAULT FALSE,
    expires_at TIMESTAMP NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_identifier (identifier)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Webhook Logs
CREATE TABLE IF NOT EXISTS webhook_logs (
    id VARCHAR(36) PRIMARY KEY,
    reference VARCHAR(100),
    payload JSON,
    source VARCHAR(50) DEFAULT 'paychangu',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ============================================
-- SEED DATA
-- ============================================

-- Providers
INSERT IGNORE INTO providers (id, code, name, type, icon, color, description, account_label, paychangu_biller_id, validation_required, packages) VALUES
(UUID(), 'ESCOM', 'ESCOM', 'electricity', 'Zap', '#EAB308', 'Electricity Company of Malawi', 'Meter Number', 'escom', TRUE, NULL),
(UUID(), 'LWB', 'Lilongwe Water Board', 'water', 'Droplets', '#06B6D4', 'Lilongwe Water Board', 'Account Number', 'llwb', TRUE, NULL),
(UUID(), 'BWB', 'Blantyre Water Board', 'water', 'Droplets', '#0EA5E9', 'Blantyre Water Board', 'Account Number', 'blwb', TRUE, NULL),
(UUID(), 'NRWB', 'Northern Region Water Board', 'water', 'Droplets', '#14B8A6', 'Northern Region Water Board', 'Account Number', 'nrwb', TRUE, NULL),
(UUID(), 'DSTV', 'DStv', 'tv', 'Tv', '#3B82F6', 'Digital Satellite Television', 'Smart Card Number', NULL, FALSE, 
    '[{"name":"DStv Premium","price":89000,"channels":200},{"name":"DStv Compact Plus","price":65000,"channels":155},{"name":"DStv Compact","price":45000,"channels":130},{"name":"DStv Family","price":28000,"channels":80},{"name":"DStv Access","price":15000,"channels":45}]'),
(UUID(), 'GOTV', 'GOtv', 'tv', 'Tv', '#8B5CF6', 'GOtv Malawi', 'IUC Number', NULL, FALSE,
    '[{"name":"GOtv Supa","price":25000,"channels":75},{"name":"GOtv Max","price":18000,"channels":55},{"name":"GOtv Plus","price":12000,"channels":40},{"name":"GOtv Value","price":8000,"channels":25},{"name":"GOtv Lite","price":5000,"channels":15}]');

-- Admin User (PIN: 7575)
-- Note: Generate proper bcrypt hash in your application
INSERT IGNORE INTO users (id, phone, email, full_name, pin_hash, is_admin, is_verified) VALUES
(UUID(), '0984664723', 'admin@myutilities.mw', 'Bilal Luwemba', '$2b$12$rKrT5H5hGF8K8J5L9M0N1O2P3Q4R5S6T7U8V9W0X1Y2Z3A4B5C6D7', TRUE, TRUE);

SELECT 'Setup complete! Tables created and seeded.' AS status;
