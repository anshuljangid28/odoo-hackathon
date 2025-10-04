# Supabase SQL Queries Guide for Odoo Expense Management

This guide provides all the SQL queries needed to set up and run your expense management system with Supabase.

## 📋 Quick Setup (Recommended)

**For immediate setup, use this file: `supabase-quick-setup.sql`**

1. Go to your Supabase Dashboard → SQL Editor
2. Copy the entire contents of `supabase-quick-setup.sql`
3. Paste and run the script
4. You should see "Database setup completed successfully! 🎉"

## 📊 Complete Database Schema

The system requires these main tables:

### Core Tables
- **`companies`** - Company information and settings
- **`users`** - User profiles (extends Supabase auth.users)
- **`departments`** - Company departments
- **`expense_categories`** - Expense categories
- **`expenses`** - Expense records
- **`expense_approvals`** - Approval workflow
- **`audit_logs`** - Audit trail
- **`currency_rates`** - Currency conversion rates

## 🔍 Key Database Operations

Based on the application analysis, here are the main operations:

### 1. User Management
```sql
-- Create user profile
INSERT INTO users (id, email, name, role, company_id, created_at)
VALUES ($1, $2, $3, $4, $5, NOW());

-- Get users by company
SELECT * FROM users WHERE company_id = $1;

-- Update user
UPDATE users SET name = $2, role = $3 WHERE id = $1;
```

### 2. Expense Management
```sql
-- Create expense
INSERT INTO expenses (user_id, company_id, title, description, amount, currency, category_id, department_id, status, created_at)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, NOW());

-- Get user expenses
SELECT e.*, c.name as category_name, d.name as department_name
FROM expenses e
LEFT JOIN expense_categories c ON e.category_id = c.id
LEFT JOIN departments d ON e.department_id = d.id
WHERE e.user_id = $1
ORDER BY e.created_at DESC;

-- Update expense status
UPDATE expenses SET status = $2, submitted_at = NOW() WHERE id = $1;
```

### 3. Approval Workflow
```sql
-- Create approval
INSERT INTO expense_approvals (expense_id, approver_id, status, comments, order_index, created_at)
VALUES ($1, $2, $3, $4, $5, NOW());

-- Get pending approvals for user
SELECT e.*, ea.status as approval_status, ea.comments
FROM expenses e
LEFT JOIN expense_approvals ea ON e.id = ea.expense_id AND ea.approver_id = $1
WHERE e.status = 'pending'
  AND e.company_id = (SELECT company_id FROM users WHERE id = $1)
ORDER BY e.created_at DESC;

-- Update approval
UPDATE expense_approvals 
SET status = $2, comments = $3, approved_at = NOW() 
WHERE id = $1;
```

### 4. Analytics Queries
```sql
-- Dashboard statistics
SELECT 
  COUNT(*) as total_expenses,
  COUNT(CASE WHEN status = 'pending' THEN 1 END) as pending,
  COUNT(CASE WHEN status = 'approved' THEN 1 END) as approved,
  COUNT(CASE WHEN status = 'rejected' THEN 1 END) as rejected,
  SUM(amount) as total_amount,
  AVG(amount) as avg_amount
FROM expenses 
WHERE company_id = $1;

-- Expenses by category
SELECT 
  c.name as category_name,
  COUNT(*) as count,
  SUM(e.amount) as total_amount
FROM expenses e
JOIN expense_categories c ON e.category_id = c.id
WHERE e.company_id = $1 AND e.created_at >= $2
GROUP BY c.name
ORDER BY total_amount DESC;

-- Top spenders
SELECT 
  u.name as user_name,
  COUNT(*) as expense_count,
  SUM(e.amount) as total_amount
FROM expenses e
JOIN users u ON e.user_id = u.id
WHERE e.company_id = $1 AND e.created_at >= $2
GROUP BY u.id, u.name
ORDER BY total_amount DESC
LIMIT 10;
```

### 5. Admin Operations
```sql
-- Create category
INSERT INTO expense_categories (name, company_id, created_at)
VALUES ($1, $2, NOW());

-- Create department
INSERT INTO departments (name, company_id, created_at)
VALUES ($1, $2, NOW());

-- Get all company data for admin
SELECT 
  (SELECT COUNT(*) FROM users WHERE company_id = $1) as user_count,
  (SELECT COUNT(*) FROM departments WHERE company_id = $1) as department_count,
  (SELECT COUNT(*) FROM expense_categories WHERE company_id = $1) as category_count,
  (SELECT COUNT(*) FROM expenses WHERE company_id = $1) as expense_count;
```

## 🔒 Security Features

### Row Level Security (RLS)
All tables have RLS enabled with policies that ensure:
- Users can only see data from their own company
- Users can only manage their own expenses
- Approvers can see expenses they need to approve
- Admins have full access within their company

### Key Security Policies
```sql
-- Users can only see their company's data
CREATE POLICY "company_isolation" ON expenses
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

-- Users can only create their own expenses
CREATE POLICY "own_expenses_only" ON expenses
  FOR INSERT WITH CHECK (user_id = auth.uid());

-- Approvers can update expenses they can approve
CREATE POLICY "approver_access" ON expenses
  FOR UPDATE USING (id IN (SELECT expense_id FROM expense_approvals WHERE approver_id = auth.uid()));
```

## 📈 Performance Optimizations

### Indexes
```sql
-- Essential indexes for performance
CREATE INDEX idx_expenses_user_id ON expenses(user_id);
CREATE INDEX idx_expenses_company_id ON expenses(company_id);
CREATE INDEX idx_expenses_status ON expenses(status);
CREATE INDEX idx_expenses_created_at ON expenses(created_at);
CREATE INDEX idx_expense_approvals_expense_id ON expense_approvals(expense_id);
CREATE INDEX idx_users_company_id ON users(company_id);
```

### Views for Common Queries
```sql
-- Expense details view
CREATE VIEW expense_details AS
SELECT 
  e.*,
  u.name as user_name,
  c.name as category_name,
  d.name as department_name
FROM expenses e
JOIN users u ON e.user_id = u.id
LEFT JOIN expense_categories c ON e.category_id = c.id
LEFT JOIN departments d ON e.department_id = d.id;
```

## 🛠️ Helper Functions

### Approval Logic
```sql
-- Check if user can approve expense
CREATE FUNCTION can_user_approve_expense(expense_id UUID, approver_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
  -- Check role, existing approvals, and ownership
  RETURN (
    SELECT role IN ('manager', 'finance', 'director', 'admin')
    FROM users WHERE id = approver_id
  ) AND NOT EXISTS (
    SELECT 1 FROM expense_approvals 
    WHERE expense_id = can_user_approve_expense.expense_id 
    AND approver_id = can_user_approve_expense.approver_id 
    AND status != 'pending'
  ) AND NOT EXISTS (
    SELECT 1 FROM expenses 
    WHERE id = expense_id AND user_id = approver_id
  );
END;
$$ LANGUAGE plpgsql;
```

## 🔄 Data Flow

### 1. User Registration
1. Supabase Auth creates user
2. Create company record
3. Create user profile with company_id
4. Set up default categories/departments

### 2. Expense Creation
1. User creates expense (draft)
2. System validates using ApprovalEngine
3. Expense saved with user_id and company_id
4. Audit log created

### 3. Approval Process
1. User submits expense (status: pending)
2. System determines required approvers
3. Approvers can approve/reject
4. System updates expense status based on approvals
5. Audit trail maintained

### 4. Analytics
1. Queries aggregate data by company
2. Time-based filtering for reports
3. Category/department breakdowns
4. User spending analysis

## 🚀 Next Steps

1. **Run the quick setup script** in Supabase SQL Editor
2. **Test the database** by creating a test company and user
3. **Update your application** to use Supabase services instead of localStorage
4. **Configure authentication** to use Supabase Auth
5. **Test all features** to ensure data flows correctly

## 📝 File Structure

- `supabase-quick-setup.sql` - **Start here** - Basic setup
- `supabase-queries.sql` - Complete schema with all features
- `supabase-migration.sql` - Alternative migration approach
- `lib/supabase-service.ts` - TypeScript service layer
- `lib/auth-context-supabase.tsx` - Supabase authentication

## 🔧 Troubleshooting

### Common Issues
1. **"relation does not exist"** - Run the setup script first
2. **"permission denied"** - Check RLS policies
3. **"invalid JWT"** - Verify API keys in .env.local
4. **"user not found"** - Ensure user profile exists in users table

### Verification Queries
```sql
-- Check if tables exist
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('companies', 'users', 'expenses', 'expense_approvals');

-- Check RLS policies
SELECT tablename, policyname FROM pg_policies 
WHERE schemaname = 'public';

-- Test data access
SELECT COUNT(*) FROM expenses WHERE company_id = (SELECT company_id FROM users WHERE id = auth.uid());
```

This setup provides a complete, secure, and scalable database for your expense management system! 🎯
