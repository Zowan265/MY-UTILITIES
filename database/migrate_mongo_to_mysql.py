#!/usr/bin/env python3
"""
My Utilities - MongoDB to MySQL Migration Script
================================================

This script migrates data from MongoDB to MySQL for the My Utilities application.

Usage:
    python migrate_mongo_to_mysql.py

Environment Variables Required:
    MONGO_URL          - MongoDB connection string
    MONGO_DB_NAME      - MongoDB database name (default: my_utilities)
    MYSQL_HOST         - MySQL host
    MYSQL_PORT         - MySQL port (default: 3306)
    MYSQL_USER         - MySQL username
    MYSQL_PASSWORD     - MySQL password
    MYSQL_DATABASE     - MySQL database name

Example:
    export MONGO_URL="mongodb://localhost:27017"
    export MONGO_DB_NAME="my_utilities"
    export MYSQL_HOST="localhost"
    export MYSQL_USER="root"
    export MYSQL_PASSWORD="password"
    export MYSQL_DATABASE="my_utilities"
    python migrate_mongo_to_mysql.py
"""

import os
import sys
import uuid
import logging
from datetime import datetime, timezone
from typing import Dict, List, Any, Optional

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('migration.log'),
        logging.StreamHandler(sys.stdout)
    ]
)
logger = logging.getLogger(__name__)

# Check for required packages
try:
    from pymongo import MongoClient
    import mysql.connector
    from mysql.connector import Error as MySQLError
except ImportError as e:
    logger.error(f"Missing required package: {e}")
    logger.info("Install required packages: pip install pymongo mysql-connector-python")
    sys.exit(1)


class MigrationConfig:
    """Configuration for migration"""
    
    def __init__(self):
        # MongoDB settings
        self.mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
        self.mongo_db_name = os.environ.get('MONGO_DB_NAME', 'my_utilities')
        
        # MySQL settings
        self.mysql_host = os.environ.get('MYSQL_HOST', 'localhost')
        self.mysql_port = int(os.environ.get('MYSQL_PORT', 3306))
        self.mysql_user = os.environ.get('MYSQL_USER', 'root')
        self.mysql_password = os.environ.get('MYSQL_PASSWORD', '')
        self.mysql_database = os.environ.get('MYSQL_DATABASE', 'my_utilities')
        
        # Migration settings
        self.batch_size = int(os.environ.get('MIGRATION_BATCH_SIZE', 1000))
        self.dry_run = os.environ.get('DRY_RUN', 'false').lower() == 'true'


class MongoDBConnection:
    """MongoDB connection handler"""
    
    def __init__(self, config: MigrationConfig):
        self.config = config
        self.client = None
        self.db = None
    
    def connect(self):
        """Connect to MongoDB"""
        try:
            self.client = MongoClient(self.config.mongo_url)
            self.db = self.client[self.config.mongo_db_name]
            # Test connection
            self.client.admin.command('ping')
            logger.info(f"Connected to MongoDB: {self.config.mongo_db_name}")
            return True
        except Exception as e:
            logger.error(f"MongoDB connection failed: {e}")
            return False
    
    def close(self):
        """Close MongoDB connection"""
        if self.client:
            self.client.close()
            logger.info("MongoDB connection closed")
    
    def get_collection(self, name: str):
        """Get a collection"""
        return self.db[name] if self.db else None
    
    def get_all_documents(self, collection_name: str) -> List[Dict]:
        """Get all documents from a collection"""
        collection = self.get_collection(collection_name)
        if collection is None:
            return []
        return list(collection.find({}))


class MySQLConnection:
    """MySQL connection handler"""
    
    def __init__(self, config: MigrationConfig):
        self.config = config
        self.connection = None
        self.cursor = None
    
    def connect(self):
        """Connect to MySQL"""
        try:
            self.connection = mysql.connector.connect(
                host=self.config.mysql_host,
                port=self.config.mysql_port,
                user=self.config.mysql_user,
                password=self.config.mysql_password,
                database=self.config.mysql_database,
                charset='utf8mb4',
                collation='utf8mb4_unicode_ci',
                autocommit=False
            )
            self.cursor = self.connection.cursor(dictionary=True)
            logger.info(f"Connected to MySQL: {self.config.mysql_database}")
            return True
        except MySQLError as e:
            logger.error(f"MySQL connection failed: {e}")
            return False
    
    def close(self):
        """Close MySQL connection"""
        if self.cursor:
            self.cursor.close()
        if self.connection:
            self.connection.close()
            logger.info("MySQL connection closed")
    
    def execute(self, query: str, params: tuple = None):
        """Execute a query"""
        try:
            self.cursor.execute(query, params)
            return True
        except MySQLError as e:
            logger.error(f"MySQL query failed: {e}")
            logger.error(f"Query: {query}")
            logger.error(f"Params: {params}")
            return False
    
    def executemany(self, query: str, params_list: List[tuple]):
        """Execute many queries"""
        try:
            self.cursor.executemany(query, params_list)
            return True
        except MySQLError as e:
            logger.error(f"MySQL executemany failed: {e}")
            return False
    
    def commit(self):
        """Commit transaction"""
        if self.connection:
            self.connection.commit()
    
    def rollback(self):
        """Rollback transaction"""
        if self.connection:
            self.connection.rollback()


class DataTransformer:
    """Transform MongoDB documents to MySQL rows"""
    
    @staticmethod
    def get_id(doc: Dict) -> str:
        """Extract or generate ID"""
        if 'id' in doc:
            return str(doc['id'])
        if '_id' in doc:
            return str(doc['_id'])
        return str(uuid.uuid4())
    
    @staticmethod
    def parse_datetime(value) -> Optional[datetime]:
        """Parse datetime from various formats"""
        if value is None:
            return None
        if isinstance(value, datetime):
            return value
        if isinstance(value, str):
            try:
                return datetime.fromisoformat(value.replace('Z', '+00:00'))
            except:
                pass
        return None
    
    @staticmethod
    def to_mysql_datetime(value) -> Optional[str]:
        """Convert to MySQL datetime format"""
        dt = DataTransformer.parse_datetime(value)
        if dt:
            return dt.strftime('%Y-%m-%d %H:%M:%S')
        return None
    
    @staticmethod
    def transform_user(doc: Dict) -> tuple:
        """Transform user document to MySQL row"""
        return (
            DataTransformer.get_id(doc),
            doc.get('phone', ''),
            doc.get('email'),
            doc.get('full_name', doc.get('name', '')),
            doc.get('pin_hash', ''),
            doc.get('is_admin', False),
            doc.get('is_verified', False),
            doc.get('language', 'en'),
            doc.get('theme', 'system'),
            doc.get('email_notifications', True),
            doc.get('sms_notifications', True),
            doc.get('biometrics_enabled', False),
            DataTransformer.to_mysql_datetime(doc.get('last_login_at')),
            doc.get('login_attempts', 0),
            DataTransformer.to_mysql_datetime(doc.get('locked_until')),
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )
    
    @staticmethod
    def transform_provider(doc: Dict) -> tuple:
        """Transform provider document to MySQL row"""
        return (
            DataTransformer.get_id(doc),
            doc.get('code', ''),
            doc.get('name', ''),
            doc.get('type', 'electricity'),
            doc.get('icon'),
            doc.get('color'),
            doc.get('logo_url'),
            doc.get('description'),
            doc.get('account_label', 'Account Number'),
            doc.get('account_pattern'),
            doc.get('is_active', True),
            doc.get('paychangu_biller_id'),
            doc.get('validation_required', False),
            doc.get('min_amount', 100),
            doc.get('max_amount', 1000000),
            doc.get('sort_order', 0),
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )
    
    @staticmethod
    def transform_transaction(doc: Dict) -> tuple:
        """Transform transaction document to MySQL row"""
        return (
            DataTransformer.get_id(doc),
            str(doc.get('user_id', '')),
            doc.get('provider_code', ''),
            doc.get('account_number', ''),
            doc.get('customer_name'),
            float(doc.get('amount', 0)),
            float(doc.get('fee', 0)),
            doc.get('currency', 'MWK'),
            doc.get('status', 'pending'),
            doc.get('reference', str(uuid.uuid4())),
            doc.get('token'),
            doc.get('token_units'),
            doc.get('package_name'),
            doc.get('location_name'),
            doc.get('payment_method', 'paychangu'),
            doc.get('paychangu_tx_ref', doc.get('paychangu_reference')),
            doc.get('paychangu_checkout_url'),
            doc.get('demo_mode', False),
            doc.get('receipt_number'),
            doc.get('receipt_url'),
            DataTransformer.to_mysql_datetime(doc.get('expires_at')),
            DataTransformer.to_mysql_datetime(doc.get('completed_at')),
            doc.get('failed_reason'),
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )
    
    @staticmethod
    def transform_saved_account(doc: Dict) -> tuple:
        """Transform saved account document to MySQL row"""
        return (
            DataTransformer.get_id(doc),
            str(doc.get('user_id', '')),
            doc.get('provider_code', doc.get('provider', '')),
            doc.get('account_number', ''),
            doc.get('customer_name'),
            doc.get('nickname'),
            doc.get('location_name'),
            doc.get('is_default', False),
            doc.get('auto_saved', False),
            DataTransformer.to_mysql_datetime(doc.get('last_used_at')),
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )
    
    @staticmethod
    def transform_subscription(doc: Dict) -> tuple:
        """Transform subscription document to MySQL row"""
        return (
            DataTransformer.get_id(doc),
            str(doc.get('user_id', '')),
            doc.get('provider_code', ''),
            doc.get('account_number', ''),
            doc.get('customer_name'),
            doc.get('package_id'),
            doc.get('package_name'),
            float(doc.get('amount', 0)) if doc.get('amount') else None,
            doc.get('status', 'active'),
            DataTransformer.to_mysql_datetime(doc.get('start_date')),
            DataTransformer.to_mysql_datetime(doc.get('expires_at')),
            doc.get('auto_renew', False),
            doc.get('reminder_days', 3),
            DataTransformer.to_mysql_datetime(doc.get('last_reminder_sent')),
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )
    
    @staticmethod
    def transform_notification(doc: Dict) -> tuple:
        """Transform notification document to MySQL row"""
        import json
        data_json = json.dumps(doc.get('data')) if doc.get('data') else None
        return (
            DataTransformer.get_id(doc),
            str(doc.get('user_id', '')),
            doc.get('title', ''),
            doc.get('message', ''),
            doc.get('type', 'info'),
            doc.get('action_url'),
            doc.get('action_text'),
            doc.get('is_read', False),
            DataTransformer.to_mysql_datetime(doc.get('read_at')),
            data_json,
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )
    
    @staticmethod
    def transform_meter(doc: Dict) -> tuple:
        """Transform meter document to MySQL row"""
        return (
            DataTransformer.get_id(doc),
            str(doc.get('user_id', '')),
            doc.get('provider_code', ''),
            doc.get('meter_number', ''),
            doc.get('customer_name'),
            doc.get('nickname'),
            float(doc.get('current_balance', 0)),
            float(doc.get('low_balance_threshold', 100)),
            doc.get('last_reading'),
            DataTransformer.to_mysql_datetime(doc.get('last_reading_date')),
            doc.get('average_daily_usage'),
            doc.get('alert_enabled', True),
            doc.get('is_active', True),
            DataTransformer.to_mysql_datetime(doc.get('created_at')) or datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        )


class MigrationRunner:
    """Main migration runner"""
    
    def __init__(self, config: MigrationConfig):
        self.config = config
        self.mongo = MongoDBConnection(config)
        self.mysql = MySQLConnection(config)
        self.stats = {
            'users': {'total': 0, 'migrated': 0, 'failed': 0},
            'providers': {'total': 0, 'migrated': 0, 'failed': 0},
            'transactions': {'total': 0, 'migrated': 0, 'failed': 0},
            'saved_accounts': {'total': 0, 'migrated': 0, 'failed': 0},
            'subscriptions': {'total': 0, 'migrated': 0, 'failed': 0},
            'notifications': {'total': 0, 'migrated': 0, 'failed': 0},
            'meters': {'total': 0, 'migrated': 0, 'failed': 0},
        }
    
    def run(self):
        """Run the migration"""
        logger.info("=" * 60)
        logger.info("Starting MongoDB to MySQL Migration")
        logger.info("=" * 60)
        
        if self.config.dry_run:
            logger.info("DRY RUN MODE - No data will be written")
        
        # Connect to databases
        if not self.mongo.connect():
            logger.error("Failed to connect to MongoDB. Aborting.")
            return False
        
        if not self.mysql.connect():
            logger.error("Failed to connect to MySQL. Aborting.")
            self.mongo.close()
            return False
        
        try:
            # Migrate in order (respecting foreign keys)
            self.migrate_users()
            self.migrate_providers()
            self.migrate_transactions()
            self.migrate_saved_accounts()
            self.migrate_subscriptions()
            self.migrate_notifications()
            self.migrate_meters()
            
            # Commit if not dry run
            if not self.config.dry_run:
                self.mysql.commit()
                logger.info("Migration committed successfully")
            
            self.print_stats()
            return True
            
        except Exception as e:
            logger.error(f"Migration failed: {e}")
            self.mysql.rollback()
            return False
            
        finally:
            self.mongo.close()
            self.mysql.close()
    
    def migrate_users(self):
        """Migrate users collection"""
        logger.info("-" * 40)
        logger.info("Migrating users...")
        
        docs = self.mongo.get_all_documents('users')
        self.stats['users']['total'] = len(docs)
        
        if not docs:
            logger.info("No users to migrate")
            return
        
        query = """
            INSERT INTO users (
                id, phone, email, full_name, pin_hash, is_admin, is_verified,
                language, theme, email_notifications, sms_notifications,
                biometrics_enabled, last_login_at, login_attempts, locked_until, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                full_name = VALUES(full_name),
                is_admin = VALUES(is_admin)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_user(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['users']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate user {doc.get('phone')}: {e}")
                self.stats['users']['failed'] += 1
        
        logger.info(f"Users: {self.stats['users']['migrated']}/{self.stats['users']['total']} migrated")
    
    def migrate_providers(self):
        """Migrate providers collection"""
        logger.info("-" * 40)
        logger.info("Migrating providers...")
        
        docs = self.mongo.get_all_documents('providers')
        self.stats['providers']['total'] = len(docs)
        
        if not docs:
            logger.info("No providers to migrate (will use seed data)")
            return
        
        query = """
            INSERT INTO providers (
                id, code, name, type, icon, color, logo_url, description,
                account_label, account_pattern, is_active, paychangu_biller_id,
                validation_required, min_amount, max_amount, sort_order, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                name = VALUES(name),
                description = VALUES(description)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_provider(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['providers']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate provider {doc.get('code')}: {e}")
                self.stats['providers']['failed'] += 1
        
        logger.info(f"Providers: {self.stats['providers']['migrated']}/{self.stats['providers']['total']} migrated")
    
    def migrate_transactions(self):
        """Migrate transactions collection"""
        logger.info("-" * 40)
        logger.info("Migrating transactions...")
        
        docs = self.mongo.get_all_documents('transactions')
        self.stats['transactions']['total'] = len(docs)
        
        if not docs:
            logger.info("No transactions to migrate")
            return
        
        query = """
            INSERT INTO transactions (
                id, user_id, provider_code, account_number, customer_name,
                amount, fee, currency, status, reference, token, token_units,
                package_name, location_name, payment_method, paychangu_tx_ref,
                paychangu_checkout_url, demo_mode, receipt_number, receipt_url,
                expires_at, completed_at, failed_reason, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                status = VALUES(status),
                completed_at = VALUES(completed_at)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_transaction(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['transactions']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate transaction {doc.get('reference')}: {e}")
                self.stats['transactions']['failed'] += 1
        
        logger.info(f"Transactions: {self.stats['transactions']['migrated']}/{self.stats['transactions']['total']} migrated")
    
    def migrate_saved_accounts(self):
        """Migrate saved_accounts collection"""
        logger.info("-" * 40)
        logger.info("Migrating saved accounts...")
        
        docs = self.mongo.get_all_documents('saved_accounts')
        self.stats['saved_accounts']['total'] = len(docs)
        
        if not docs:
            logger.info("No saved accounts to migrate")
            return
        
        query = """
            INSERT INTO saved_accounts (
                id, user_id, provider_code, account_number, customer_name,
                nickname, location_name, is_default, auto_saved, last_used_at, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                nickname = VALUES(nickname)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_saved_account(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['saved_accounts']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate saved account: {e}")
                self.stats['saved_accounts']['failed'] += 1
        
        logger.info(f"Saved accounts: {self.stats['saved_accounts']['migrated']}/{self.stats['saved_accounts']['total']} migrated")
    
    def migrate_subscriptions(self):
        """Migrate subscriptions collection"""
        logger.info("-" * 40)
        logger.info("Migrating subscriptions...")
        
        docs = self.mongo.get_all_documents('subscriptions')
        self.stats['subscriptions']['total'] = len(docs)
        
        if not docs:
            logger.info("No subscriptions to migrate")
            return
        
        query = """
            INSERT INTO subscriptions (
                id, user_id, provider_code, account_number, customer_name,
                package_id, package_name, amount, status, start_date,
                expires_at, auto_renew, reminder_days, last_reminder_sent, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                status = VALUES(status),
                expires_at = VALUES(expires_at)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_subscription(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['subscriptions']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate subscription: {e}")
                self.stats['subscriptions']['failed'] += 1
        
        logger.info(f"Subscriptions: {self.stats['subscriptions']['migrated']}/{self.stats['subscriptions']['total']} migrated")
    
    def migrate_notifications(self):
        """Migrate notifications collection"""
        logger.info("-" * 40)
        logger.info("Migrating notifications...")
        
        docs = self.mongo.get_all_documents('notifications')
        self.stats['notifications']['total'] = len(docs)
        
        if not docs:
            logger.info("No notifications to migrate")
            return
        
        query = """
            INSERT INTO notifications (
                id, user_id, title, message, type, action_url,
                action_text, is_read, read_at, data, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                is_read = VALUES(is_read)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_notification(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['notifications']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate notification: {e}")
                self.stats['notifications']['failed'] += 1
        
        logger.info(f"Notifications: {self.stats['notifications']['migrated']}/{self.stats['notifications']['total']} migrated")
    
    def migrate_meters(self):
        """Migrate meters collection"""
        logger.info("-" * 40)
        logger.info("Migrating meters...")
        
        docs = self.mongo.get_all_documents('meters')
        self.stats['meters']['total'] = len(docs)
        
        if not docs:
            logger.info("No meters to migrate")
            return
        
        query = """
            INSERT INTO meters (
                id, user_id, provider_code, meter_number, customer_name,
                nickname, current_balance, low_balance_threshold, last_reading,
                last_reading_date, average_daily_usage, alert_enabled, is_active, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                current_balance = VALUES(current_balance),
                last_reading = VALUES(last_reading)
        """
        
        for doc in docs:
            try:
                row = DataTransformer.transform_meter(doc)
                if not self.config.dry_run:
                    self.mysql.execute(query, row)
                self.stats['meters']['migrated'] += 1
            except Exception as e:
                logger.error(f"Failed to migrate meter: {e}")
                self.stats['meters']['failed'] += 1
        
        logger.info(f"Meters: {self.stats['meters']['migrated']}/{self.stats['meters']['total']} migrated")
    
    def print_stats(self):
        """Print migration statistics"""
        logger.info("=" * 60)
        logger.info("Migration Statistics")
        logger.info("=" * 60)
        
        total_records = 0
        total_migrated = 0
        total_failed = 0
        
        for table, stats in self.stats.items():
            total_records += stats['total']
            total_migrated += stats['migrated']
            total_failed += stats['failed']
            
            status = "✓" if stats['failed'] == 0 else "✗"
            logger.info(f"{status} {table}: {stats['migrated']}/{stats['total']} migrated, {stats['failed']} failed")
        
        logger.info("-" * 40)
        logger.info(f"Total: {total_migrated}/{total_records} records migrated")
        logger.info(f"Failed: {total_failed} records")
        
        if self.config.dry_run:
            logger.info("(DRY RUN - No data was actually written)")


def main():
    """Main entry point"""
    import argparse
    
    parser = argparse.ArgumentParser(description='Migrate MongoDB to MySQL for My Utilities')
    parser.add_argument('--dry-run', action='store_true', help='Run without writing data')
    parser.add_argument('--mongo-url', help='MongoDB connection URL')
    parser.add_argument('--mysql-host', help='MySQL host')
    parser.add_argument('--mysql-user', help='MySQL username')
    parser.add_argument('--mysql-password', help='MySQL password')
    parser.add_argument('--mysql-database', help='MySQL database name')
    
    args = parser.parse_args()
    
    # Override config with command line args
    if args.dry_run:
        os.environ['DRY_RUN'] = 'true'
    if args.mongo_url:
        os.environ['MONGO_URL'] = args.mongo_url
    if args.mysql_host:
        os.environ['MYSQL_HOST'] = args.mysql_host
    if args.mysql_user:
        os.environ['MYSQL_USER'] = args.mysql_user
    if args.mysql_password:
        os.environ['MYSQL_PASSWORD'] = args.mysql_password
    if args.mysql_database:
        os.environ['MYSQL_DATABASE'] = args.mysql_database
    
    config = MigrationConfig()
    runner = MigrationRunner(config)
    
    success = runner.run()
    sys.exit(0 if success else 1)


if __name__ == '__main__':
    main()
