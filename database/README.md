# My Utilities - MySQL Database

Production-ready MySQL schema for hosting on any cloud provider.

## Files

| File | Description |
|------|-------------|
| `mysql_schema.sql` | Complete schema with all tables, views, procedures, and seed data |
| `mysql_quick_setup.sql` | Quick setup script that creates database and user |

## Compatible Hosting Providers

- ✅ AWS RDS MySQL / Aurora
- ✅ Google Cloud SQL
- ✅ Azure Database for MySQL
- ✅ PlanetScale
- ✅ DigitalOcean Managed MySQL
- ✅ Railway
- ✅ Render
- ✅ Self-hosted MySQL 8.0+

## Quick Setup

### Option 1: Using MySQL CLI

```bash
# Connect to MySQL server
mysql -h your-host.com -u root -p

# Create database and run schema
mysql> SOURCE /path/to/mysql_quick_setup.sql;
```

### Option 2: Step by Step

```bash
# 1. Create database
mysql -h hostname -u root -p -e "CREATE DATABASE my_utilities CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"

# 2. Import schema
mysql -h hostname -u root -p my_utilities < mysql_schema.sql

# 3. Create app user (optional but recommended)
mysql -h hostname -u root -p -e "CREATE USER 'myutilities_app'@'%' IDENTIFIED BY 'your_secure_password';"
mysql -h hostname -u root -p -e "GRANT ALL PRIVILEGES ON my_utilities.* TO 'myutilities_app'@'%';"
mysql -h hostname -u root -p -e "FLUSH PRIVILEGES;"
```

### Option 3: Using GUI Tools

1. Connect using MySQL Workbench, DBeaver, or phpMyAdmin
2. Create new database: `my_utilities`
3. Run the contents of `mysql_schema.sql`

## Tables Overview

| Table | Description |
|-------|-------------|
| `users` | User accounts with PIN authentication |
| `user_sessions` | Multi-device session management |
| `providers` | Utility providers (ESCOM, Water Boards, DStv, etc.) |
| `tv_packages` | TV subscription packages |
| `provider_locations` | Official provider office locations |
| `location_tags` | User-saved location tags |
| `transactions` | Payment transaction records |
| `saved_accounts` | User's saved meter/account numbers |
| `meters` | Meter monitoring data |
| `subscriptions` | TV/Internet subscription tracking |
| `notifications` | User notifications |
| `notification_settings` | User notification preferences |
| `otp_codes` | One-time password codes |
| `webhook_logs` | Payment gateway webhook logs |
| `audit_logs` | Security audit trail |
| `app_settings` | Application configuration |

## Views

| View | Description |
|------|-------------|
| `v_daily_transactions` | Daily transaction summary by provider |
| `v_user_summary` | User activity and spending summary |
| `v_expiring_subscriptions` | Subscriptions expiring within 7 days |
| `v_provider_performance` | Provider success rates and revenue |

## Stored Procedures

| Procedure | Description |
|-----------|-------------|
| `sp_cleanup_expired_otps()` | Delete expired OTP codes |
| `sp_cleanup_old_webhooks()` | Delete webhook logs older than 90 days |
| `sp_update_subscription_statuses()` | Update expiring/expired subscriptions |

## Environment Variables

Set these in your backend `.env` file:

```env
# MySQL Connection (choose one format)

# Standard format
MYSQL_HOST=your-host.com
MYSQL_PORT=3306
MYSQL_USER=myutilities_app
MYSQL_PASSWORD=your_secure_password
MYSQL_DATABASE=my_utilities

# OR Connection URL format
DATABASE_URL=mysql://myutilities_app:password@host:3306/my_utilities
```

## Cloud Provider Setup

### AWS RDS

```bash
# Create RDS instance via AWS Console or CLI
aws rds create-db-instance \
    --db-instance-identifier my-utilities-db \
    --db-instance-class db.t3.micro \
    --engine mysql \
    --engine-version 8.0 \
    --master-username admin \
    --master-user-password YourPassword123 \
    --allocated-storage 20

# Connect and run schema
mysql -h my-utilities-db.xxxxx.region.rds.amazonaws.com -u admin -p my_utilities < mysql_schema.sql
```

### PlanetScale

```bash
# Install PlanetScale CLI
brew install planetscale/tap/pscale

# Create database
pscale database create my-utilities --region us-east

# Connect and run schema
pscale shell my-utilities main < mysql_schema.sql
```

### Railway

1. Create MySQL database in Railway dashboard
2. Get connection string from Variables
3. Use MySQL client to import schema:
```bash
mysql -h containers-us-west-xxx.railway.app -u root -pPassword -P 1234 railway < mysql_schema.sql
```

## Security Notes

1. **Change default passwords** in `mysql_quick_setup.sql`
2. **Use SSL/TLS** for database connections in production
3. **Restrict IP access** to database server
4. **Enable audit logging** for compliance
5. **Regular backups** - most cloud providers offer automated backups

## Migration from MongoDB

If migrating from the existing MongoDB database, use the provided migration script:

### Prerequisites

```bash
pip install -r requirements.txt
```

### Run Migration

```bash
# Set environment variables
export MONGO_URL="mongodb://localhost:27017"
export MONGO_DB_NAME="my_utilities"
export MYSQL_HOST="your-mysql-host.com"
export MYSQL_USER="myutilities_app"
export MYSQL_PASSWORD="your_password"
export MYSQL_DATABASE="my_utilities"

# Run migration (dry run first to test)
python migrate_mongo_to_mysql.py --dry-run

# Run actual migration
python migrate_mongo_to_mysql.py
```

### Command Line Options

```bash
python migrate_mongo_to_mysql.py --help

Options:
  --dry-run           Run without writing data (test mode)
  --mongo-url         MongoDB connection URL
  --mysql-host        MySQL host
  --mysql-user        MySQL username
  --mysql-password    MySQL password
  --mysql-database    MySQL database name
```

### What Gets Migrated

| MongoDB Collection | MySQL Table |
|-------------------|-------------|
| users | users |
| providers | providers |
| transactions | transactions |
| saved_accounts | saved_accounts |
| subscriptions | subscriptions |
| notifications | notifications |
| meters | meters |

### Migration Log

The script creates a `migration.log` file with detailed migration results.

## Support

For issues or questions about the database schema, refer to the main application documentation.
