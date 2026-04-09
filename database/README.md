# My Utilities - Database Setup Guide

## MySQL Setup

### Prerequisites
- MySQL 5.7+ or MariaDB 10.3+
- A MySQL user with CREATE, INSERT, UPDATE, DELETE permissions

### Quick Setup

1. **Create the database:**
   ```bash
   mysql -u root -p -e "CREATE DATABASE myutilities CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
   ```

2. **Run the setup script:**
   ```bash
   mysql -u your_user -p myutilities < mysql_quick_setup.sql
   ```
   
   Or for the full schema with views and additional indexes:
   ```bash
   mysql -u your_user -p myutilities < mysql_schema.sql
   ```

3. **Configure backend `.env`:**
   ```env
   DATABASE_TYPE=mysql
   MYSQL_HOST=localhost
   MYSQL_PORT=3306
   MYSQL_USER=your_user
   MYSQL_PASSWORD=your_password
   MYSQL_DATABASE=myutilities
   ```

### Tables Created

| Table | Description |
|-------|-------------|
| `users` | User accounts with PIN authentication |
| `providers` | Utility providers (ESCOM, Water Boards, DStv, etc.) |
| `transactions` | Payment transactions |
| `saved_accounts` | Saved meter numbers for quick reuse |
| `notifications` | User notifications |
| `notification_settings` | User notification preferences |
| `otp_codes` | One-time passwords for verification |
| `webhook_logs` | PayChangu webhook logs |

### Default Data

The setup script creates:
- 6 providers (ESCOM, LWB, BWB, NRWB, DStv, GOtv)
- TV packages for DStv and GOtv
- Admin user: **0984664723** / PIN: **7575**

### Unique Constraints (No Duplicates)

The schema includes unique constraints to prevent duplicate entries:

- `users.phone` - One account per phone number
- `users.email` - One account per email
- `providers.code` - Unique provider codes
- `transactions.reference` - Unique transaction references
- `saved_accounts (user_id, provider_code, account_number)` - One saved account per user/provider/meter combo

### Hosting Requirements

For shared hosting with MySQL:
1. Create a database via cPanel/phpMyAdmin
2. Import `mysql_quick_setup.sql` via phpMyAdmin
3. Update your backend `.env` with the database credentials
4. Deploy the backend files

### Troubleshooting

**Error: Duplicate entry**
- The `INSERT IGNORE` statements skip duplicates
- Run `mysql_quick_setup.sql` again safely

**Error: Access denied**
- Check your MySQL username and password
- Ensure the user has permissions on the database

**Error: Unknown character set**
- Your MySQL version may not support utf8mb4
- Replace `utf8mb4` with `utf8` in the SQL file

---

## MongoDB Setup (Alternative)

If your host supports MongoDB, use these settings in `backend/.env`:

```env
DATABASE_TYPE=mongodb
MONGO_URL=mongodb://localhost:27017
DB_NAME=myutilities
```

MongoDB collections are auto-created on first use.
