-- =====================================================
-- SUPABASE SQL QUERIES FOR ODOO EXPENSE MANAGEMENT
-- =====================================================
-- This file contains all the SQL queries needed to run the expense management system
-- Run these queries in your Supabase SQL Editor

-- =====================================================
-- 1. DATABASE SCHEMA SETUP
-- =====================================================

-- Enable necessary extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Create companies table
CREATE TABLE IF NOT EXISTS companies (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  admin_id UUID REFERENCES auth.users(id) ON DELETE CASCADE
);

-- Create departments table
CREATE TABLE IF NOT EXISTS departments (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  manager_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create expense_categories table
CREATE TABLE IF NOT EXISTS expense_categories (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create users table (extends auth.users)
CREATE TABLE IF NOT EXISTS users (
  id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
  email TEXT NOT NULL,
  name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('employee', 'manager', 'finance', 'director', 'admin')),
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  department_id UUID REFERENCES departments(id) ON DELETE SET NULL,
  manager_id UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create expenses table
CREATE TABLE IF NOT EXISTS expenses (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT,
  amount DECIMAL(10,2) NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  category_id UUID REFERENCES expense_categories(id) ON DELETE SET NULL,
  department_id UUID REFERENCES departments(id) ON DELETE SET NULL,
  receipt_url TEXT,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'pending', 'approved', 'rejected', 'paid')),
  submitted_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create expense_approvals table
CREATE TABLE IF NOT EXISTS expense_approvals (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  expense_id UUID REFERENCES expenses(id) ON DELETE CASCADE,
  approver_id UUID REFERENCES users(id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  comments TEXT,
  approved_at TIMESTAMP WITH TIME ZONE,
  order_index INTEGER NOT NULL DEFAULT 1,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create audit_logs table
CREATE TABLE IF NOT EXISTS audit_logs (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  entity_type TEXT NOT NULL CHECK (entity_type IN ('expense', 'user', 'company', 'approval')),
  entity_id UUID NOT NULL,
  action TEXT NOT NULL,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  details JSONB
);

-- Create currency_rates table
CREATE TABLE IF NOT EXISTS currency_rates (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  from_currency TEXT NOT NULL,
  to_currency TEXT NOT NULL,
  rate DECIMAL(10,6) NOT NULL,
  last_updated TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- =====================================================
-- 2. INDEXES FOR PERFORMANCE
-- =====================================================

CREATE INDEX IF NOT EXISTS idx_expenses_user_id ON expenses(user_id);
CREATE INDEX IF NOT EXISTS idx_expenses_company_id ON expenses(company_id);
CREATE INDEX IF NOT EXISTS idx_expenses_status ON expenses(status);
CREATE INDEX IF NOT EXISTS idx_expenses_created_at ON expenses(created_at);
CREATE INDEX IF NOT EXISTS idx_expense_approvals_expense_id ON expense_approvals(expense_id);
CREATE INDEX IF NOT EXISTS idx_expense_approvals_approver_id ON expense_approvals(approver_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_entity ON audit_logs(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_users_company_id ON users(company_id);
CREATE INDEX IF NOT EXISTS idx_departments_company_id ON departments(company_id);
CREATE INDEX IF NOT EXISTS idx_categories_company_id ON expense_categories(company_id);

-- =====================================================
-- 3. ROW LEVEL SECURITY (RLS) POLICIES
-- =====================================================

-- Enable RLS on all tables
ALTER TABLE companies ENABLE ROW LEVEL SECURITY;
ALTER TABLE departments ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE currency_rates ENABLE ROW LEVEL SECURITY;

-- Companies policies
CREATE POLICY "Users can view their own company" ON companies
  FOR SELECT USING (
    id IN (
      SELECT company_id FROM users WHERE id = auth.uid()
    )
  );

CREATE POLICY "Admins can manage their company" ON companies
  FOR ALL USING (
    admin_id = auth.uid()
  );

-- Departments policies
CREATE POLICY "Users can view departments in their company" ON departments
  FOR SELECT USING (
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid()
    )
  );

CREATE POLICY "Admins can manage departments" ON departments
  FOR ALL USING (
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director')
    )
  );

-- Categories policies
CREATE POLICY "Users can view categories in their company" ON expense_categories
  FOR SELECT USING (
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid()
    )
  );

CREATE POLICY "Admins can manage categories" ON expense_categories
  FOR ALL USING (
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director')
    )
  );

-- Users policies
CREATE POLICY "Users can view users in their company" ON users
  FOR SELECT USING (
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid()
    )
  );

CREATE POLICY "Users can update their own profile" ON users
  FOR UPDATE USING (id = auth.uid());

CREATE POLICY "Admins can manage users" ON users
  FOR ALL USING (
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director')
    )
  );

-- Expenses policies
CREATE POLICY "Users can view their own expenses" ON expenses
  FOR SELECT USING (
    user_id = auth.uid() OR
    company_id IN (
      SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director', 'finance', 'manager')
    )
  );

CREATE POLICY "Users can create their own expenses" ON expenses
  FOR INSERT WITH CHECK (user_id = auth.uid());

CREATE POLICY "Users can update their own expenses" ON expenses
  FOR UPDATE USING (user_id = auth.uid());

CREATE POLICY "Approvers can update expenses they can approve" ON expenses
  FOR UPDATE USING (
    id IN (
      SELECT expense_id FROM expense_approvals 
      WHERE approver_id = auth.uid() AND status = 'pending'
    )
  );

-- Expense approvals policies
CREATE POLICY "Users can view approvals for their expenses" ON expense_approvals
  FOR SELECT USING (
    expense_id IN (
      SELECT id FROM expenses WHERE user_id = auth.uid()
    ) OR
    approver_id = auth.uid() OR
    expense_id IN (
      SELECT id FROM expenses WHERE company_id IN (
        SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director', 'finance', 'manager')
      )
    )
  );

CREATE POLICY "Approvers can manage their approvals" ON expense_approvals
  FOR ALL USING (approver_id = auth.uid());

-- Audit logs policies
CREATE POLICY "Users can view audit logs for their company" ON audit_logs
  FOR SELECT USING (
    user_id IN (
      SELECT id FROM users WHERE company_id IN (
        SELECT company_id FROM users WHERE id = auth.uid()
      )
    )
  );

-- Currency rates policies
CREATE POLICY "Anyone can view currency rates" ON currency_rates
  FOR SELECT USING (true);

-- =====================================================
-- 4. HELPER FUNCTIONS
-- =====================================================

-- Function to get user's company ID
CREATE OR REPLACE FUNCTION get_user_company_id(user_id UUID)
RETURNS UUID AS $$
BEGIN
  RETURN (SELECT company_id FROM users WHERE id = user_id);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to check if user can approve expense
CREATE OR REPLACE FUNCTION can_user_approve_expense(expense_id UUID, approver_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
  expense_amount DECIMAL(10,2);
  approver_role TEXT;
BEGIN
  -- Get expense amount
  SELECT amount INTO expense_amount FROM expenses WHERE id = expense_id;
  
  -- Get approver role
  SELECT role INTO approver_role FROM users WHERE id = approver_id;
  
  -- Check if user has approval role
  IF approver_role NOT IN ('manager', 'finance', 'director', 'admin') THEN
    RETURN FALSE;
  END IF;
  
  -- Check if user already approved/rejected
  IF EXISTS (
    SELECT 1 FROM expense_approvals 
    WHERE expense_id = can_user_approve_expense.expense_id 
    AND approver_id = can_user_approve_expense.approver_id 
    AND status != 'pending'
  ) THEN
    RETURN FALSE;
  END IF;
  
  -- Check if user can't approve their own expense
  IF EXISTS (
    SELECT 1 FROM expenses 
    WHERE id = expense_id AND user_id = approver_id
  ) THEN
    RETURN FALSE;
  END IF;
  
  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to get required approvers based on amount
CREATE OR REPLACE FUNCTION get_required_approvers(expense_amount DECIMAL)
RETURNS TEXT[] AS $$
BEGIN
  IF expense_amount <= 1000 THEN
    RETURN ARRAY['manager'];
  ELSIF expense_amount <= 5000 THEN
    RETURN ARRAY['manager', 'finance'];
  ELSIF expense_amount <= 10000 THEN
    RETURN ARRAY['manager', 'finance', 'director'];
  ELSE
    RETURN ARRAY['manager', 'finance', 'director', 'admin'];
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- 5. SAMPLE DATA INSERTION
-- =====================================================

-- Insert default expense categories (will be created for each company)
INSERT INTO expense_categories (name, company_id) VALUES 
  ('Meals', (SELECT id FROM companies LIMIT 1)),
  ('Transportation', (SELECT id FROM companies LIMIT 1)),
  ('Accommodation', (SELECT id FROM companies LIMIT 1)),
  ('Office Supplies', (SELECT id FROM companies LIMIT 1)),
  ('Travel', (SELECT id FROM companies LIMIT 1)),
  ('Entertainment', (SELECT id FROM companies LIMIT 1)),
  ('Training', (SELECT id FROM companies LIMIT 1)),
  ('Equipment', (SELECT id FROM companies LIMIT 1))
ON CONFLICT DO NOTHING;

-- Insert default departments (will be created for each company)
INSERT INTO departments (name, company_id) VALUES 
  ('Engineering', (SELECT id FROM companies LIMIT 1)),
  ('Sales', (SELECT id FROM companies LIMIT 1)),
  ('Marketing', (SELECT id FROM companies LIMIT 1)),
  ('HR', (SELECT id FROM companies LIMIT 1)),
  ('Finance', (SELECT id FROM companies LIMIT 1)),
  ('Operations', (SELECT id FROM companies LIMIT 1)),
  ('Customer Support', (SELECT id FROM companies LIMIT 1))
ON CONFLICT DO NOTHING;

-- Insert sample currency rates
INSERT INTO currency_rates (from_currency, to_currency, rate) VALUES 
  ('USD', 'EUR', 0.85),
  ('USD', 'GBP', 0.73),
  ('USD', 'JPY', 110.0),
  ('USD', 'CAD', 1.25),
  ('USD', 'AUD', 1.35),
  ('USD', 'INR', 75.0),
  ('EUR', 'USD', 1.18),
  ('GBP', 'USD', 1.37),
  ('JPY', 'USD', 0.009),
  ('CAD', 'USD', 0.80),
  ('AUD', 'USD', 0.74),
  ('INR', 'USD', 0.013)
ON CONFLICT DO NOTHING;

-- =====================================================
-- 6. COMMON QUERIES FOR THE APPLICATION
-- =====================================================

-- Get user's expenses with approval status
-- This query is used in the expenses page
/*
SELECT 
  e.*,
  c.name as category_name,
  d.name as department_name,
  u.name as user_name,
  COUNT(ea.id) as approval_count,
  COUNT(CASE WHEN ea.status = 'approved' THEN 1 END) as approved_count
FROM expenses e
LEFT JOIN expense_categories c ON e.category_id = c.id
LEFT JOIN departments d ON e.department_id = d.id
LEFT JOIN users u ON e.user_id = u.id
LEFT JOIN expense_approvals ea ON e.id = ea.expense_id
WHERE e.user_id = $1
GROUP BY e.id, c.name, d.name, u.name
ORDER BY e.created_at DESC;
*/

-- Get pending expenses for approval
-- This query is used in the approvals page
/*
SELECT 
  e.*,
  c.name as category_name,
  d.name as department_name,
  u.name as user_name,
  ea.status as approval_status,
  ea.comments as approval_comments
FROM expenses e
LEFT JOIN expense_categories c ON e.category_id = c.id
LEFT JOIN departments d ON e.department_id = d.id
LEFT JOIN users u ON e.user_id = u.id
LEFT JOIN expense_approvals ea ON e.id = ea.expense_id AND ea.approver_id = $1
WHERE e.status = 'pending'
  AND e.company_id = (SELECT company_id FROM users WHERE id = $1)
  AND can_user_approve_expense(e.id, $1) = true
ORDER BY e.created_at DESC;
*/

-- Get analytics data for dashboard
-- This query is used in the analytics page
/*
SELECT 
  DATE_TRUNC('week', e.created_at) as week,
  COUNT(*) as expense_count,
  SUM(e.amount) as total_amount,
  AVG(e.amount) as avg_amount,
  COUNT(CASE WHEN e.status = 'pending' THEN 1 END) as pending_count,
  COUNT(CASE WHEN e.status = 'approved' THEN 1 END) as approved_count,
  COUNT(CASE WHEN e.status = 'rejected' THEN 1 END) as rejected_count
FROM expenses e
WHERE e.company_id = $1
  AND e.created_at >= $2
GROUP BY DATE_TRUNC('week', e.created_at)
ORDER BY week DESC;
*/

-- Get expenses by category for analytics
/*
SELECT 
  c.name as category_name,
  COUNT(*) as expense_count,
  SUM(e.amount) as total_amount,
  AVG(e.amount) as avg_amount
FROM expenses e
JOIN expense_categories c ON e.category_id = c.id
WHERE e.company_id = $1
  AND e.created_at >= $2
GROUP BY c.name
ORDER BY total_amount DESC;
*/

-- Get top spenders for analytics
/*
SELECT 
  u.name as user_name,
  u.role,
  COUNT(*) as expense_count,
  SUM(e.amount) as total_amount,
  AVG(e.amount) as avg_amount
FROM expenses e
JOIN users u ON e.user_id = u.id
WHERE e.company_id = $1
  AND e.created_at >= $2
GROUP BY u.id, u.name, u.role
ORDER BY total_amount DESC
LIMIT 10;
*/

-- Get expenses by department for analytics
/*
SELECT 
  d.name as department_name,
  COUNT(*) as expense_count,
  SUM(e.amount) as total_amount,
  AVG(e.amount) as avg_amount
FROM expenses e
JOIN departments d ON e.department_id = d.id
WHERE e.company_id = $1
  AND e.created_at >= $2
GROUP BY d.name
ORDER BY total_amount DESC;
*/

-- =====================================================
-- 7. TRIGGERS FOR AUTOMATION
-- =====================================================

-- Trigger to automatically create audit log when expense is created
CREATE OR REPLACE FUNCTION create_expense_audit_log()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO audit_logs (entity_type, entity_id, action, user_id, details)
  VALUES (
    'expense',
    NEW.id,
    CASE 
      WHEN NEW.status = 'draft' THEN 'created_draft'
      WHEN NEW.status = 'pending' THEN 'submitted'
      ELSE 'updated'
    END,
    NEW.user_id,
    jsonb_build_object(
      'title', NEW.title,
      'amount', NEW.amount,
      'currency', NEW.currency,
      'status', NEW.status
    )
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER expense_audit_trigger
  AFTER INSERT OR UPDATE ON expenses
  FOR EACH ROW
  EXECUTE FUNCTION create_expense_audit_log();

-- Trigger to automatically create audit log when approval is created/updated
CREATE OR REPLACE FUNCTION create_approval_audit_log()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO audit_logs (entity_type, entity_id, action, user_id, details)
  VALUES (
    'approval',
    NEW.id,
    NEW.status,
    NEW.approver_id,
    jsonb_build_object(
      'expense_id', NEW.expense_id,
      'comments', NEW.comments,
      'order_index', NEW.order_index
    )
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER approval_audit_trigger
  AFTER INSERT OR UPDATE ON expense_approvals
  FOR EACH ROW
  EXECUTE FUNCTION create_approval_audit_log();

-- =====================================================
-- 8. VIEWS FOR COMMON QUERIES
-- =====================================================

-- View for expense details with all related information
CREATE OR REPLACE VIEW expense_details AS
SELECT 
  e.id,
  e.title,
  e.description,
  e.amount,
  e.currency,
  e.status,
  e.submitted_at,
  e.created_at,
  e.receipt_url,
  u.name as user_name,
  u.email as user_email,
  u.role as user_role,
  c.name as category_name,
  d.name as department_name,
  comp.name as company_name,
  comp.currency as company_currency
FROM expenses e
JOIN users u ON e.user_id = u.id
LEFT JOIN expense_categories c ON e.category_id = c.id
LEFT JOIN departments d ON e.department_id = d.id
JOIN companies comp ON e.company_id = comp.id;

-- View for approval details
CREATE OR REPLACE VIEW approval_details AS
SELECT 
  ea.id,
  ea.expense_id,
  ea.status as approval_status,
  ea.comments,
  ea.approved_at,
  ea.order_index,
  ea.created_at,
  u.name as approver_name,
  u.role as approver_role,
  e.title as expense_title,
  e.amount as expense_amount,
  e.currency as expense_currency
FROM expense_approvals ea
JOIN users u ON ea.approver_id = u.id
JOIN expenses e ON ea.expense_id = e.id;

-- View for dashboard statistics
CREATE OR REPLACE VIEW dashboard_stats AS
SELECT 
  company_id,
  COUNT(*) as total_expenses,
  COUNT(CASE WHEN status = 'pending' THEN 1 END) as pending_expenses,
  COUNT(CASE WHEN status = 'approved' THEN 1 END) as approved_expenses,
  COUNT(CASE WHEN status = 'rejected' THEN 1 END) as rejected_expenses,
  SUM(amount) as total_amount,
  AVG(amount) as avg_amount,
  MAX(created_at) as last_expense_date
FROM expenses
GROUP BY company_id;

-- =====================================================
-- 9. CLEANUP AND MAINTENANCE QUERIES
-- =====================================================

-- Clean up old audit logs (older than 1 year)
-- Run this periodically to keep the database clean
/*
DELETE FROM audit_logs 
WHERE timestamp < NOW() - INTERVAL '1 year';
*/

-- Update currency rates (this would typically be done via an external API)
-- Example for updating USD to EUR rate
/*
UPDATE currency_rates 
SET rate = 0.87, last_updated = NOW()
WHERE from_currency = 'USD' AND to_currency = 'EUR';
*/

-- =====================================================
-- 10. VERIFICATION QUERIES
-- =====================================================

-- Check if all tables exist
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
  AND table_name IN ('companies', 'departments', 'expense_categories', 'users', 'expenses', 'expense_approvals', 'audit_logs', 'currency_rates');

-- Check RLS policies
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual
FROM pg_policies 
WHERE schemaname = 'public'
ORDER BY tablename, policyname;

-- Check indexes
SELECT indexname, tablename, indexdef
FROM pg_indexes 
WHERE schemaname = 'public'
ORDER BY tablename, indexname;
