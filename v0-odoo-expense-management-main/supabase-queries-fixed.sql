-- =====================================================
-- SUPABASE SQL QUERIES FOR ODOO EXPENSE MANAGEMENT (FIXED)
-- =====================================================
-- This file handles existing policies and objects gracefully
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

-- Drop existing policies if they exist (to avoid conflicts)
DROP POLICY IF EXISTS "Users can view their own company" ON companies;
DROP POLICY IF EXISTS "Admins can manage their company" ON companies;
DROP POLICY IF EXISTS "Users can view departments in their company" ON departments;
DROP POLICY IF EXISTS "Admins can manage departments" ON departments;
DROP POLICY IF EXISTS "Users can view categories in their company" ON expense_categories;
DROP POLICY IF EXISTS "Admins can manage categories" ON expense_categories;
DROP POLICY IF EXISTS "Users can view users in their company" ON users;
DROP POLICY IF EXISTS "Users can update their own profile" ON users;
DROP POLICY IF EXISTS "Admins can manage users" ON users;
DROP POLICY IF EXISTS "Users can view their own expenses" ON expenses;
DROP POLICY IF EXISTS "Users can create their own expenses" ON expenses;
DROP POLICY IF EXISTS "Users can update their own expenses" ON expenses;
DROP POLICY IF EXISTS "Approvers can update expenses they can approve" ON expenses;
DROP POLICY IF EXISTS "Users can view approvals for their expenses" ON expense_approvals;
DROP POLICY IF EXISTS "Approvers can manage their approvals" ON expense_approvals;
DROP POLICY IF EXISTS "Users can view audit logs for their company" ON audit_logs;
DROP POLICY IF EXISTS "Anyone can view currency rates" ON currency_rates;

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
-- 5. SAMPLE DATA INSERTION (ONLY IF NO COMPANIES EXIST)
-- =====================================================

-- Insert default expense categories (only if no companies exist yet)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM companies LIMIT 1) THEN
    -- This will be skipped if companies already exist
    NULL;
  ELSE
    -- Insert categories for existing companies
    INSERT INTO expense_categories (name, company_id) 
    SELECT 'Meals', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO expense_categories (name, company_id) 
    SELECT 'Transportation', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO expense_categories (name, company_id) 
    SELECT 'Accommodation', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO expense_categories (name, company_id) 
    SELECT 'Office Supplies', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO expense_categories (name, company_id) 
    SELECT 'Travel', id FROM companies
    ON CONFLICT DO NOTHING;
  END IF;
END $$;

-- Insert default departments (only if no companies exist yet)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM companies LIMIT 1) THEN
    -- This will be skipped if companies already exist
    NULL;
  ELSE
    -- Insert departments for existing companies
    INSERT INTO departments (name, company_id) 
    SELECT 'Engineering', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO departments (name, company_id) 
    SELECT 'Sales', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO departments (name, company_id) 
    SELECT 'Marketing', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO departments (name, company_id) 
    SELECT 'HR', id FROM companies
    ON CONFLICT DO NOTHING;
    
    INSERT INTO departments (name, company_id) 
    SELECT 'Finance', id FROM companies
    ON CONFLICT DO NOTHING;
  END IF;
END $$;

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
-- 6. TRIGGERS FOR AUTOMATION
-- =====================================================

-- Drop existing triggers if they exist
DROP TRIGGER IF EXISTS expense_audit_trigger ON expenses;
DROP TRIGGER IF EXISTS approval_audit_trigger ON expense_approvals;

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
-- 7. VIEWS FOR COMMON QUERIES
-- =====================================================

-- Drop existing views if they exist
DROP VIEW IF EXISTS expense_details;
DROP VIEW IF EXISTS approval_details;
DROP VIEW IF EXISTS dashboard_stats;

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
-- 8. VERIFICATION QUERIES
-- =====================================================

-- Check if all tables exist
SELECT 'Tables created:' as status, table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
  AND table_name IN ('companies', 'departments', 'expense_categories', 'users', 'expenses', 'expense_approvals', 'audit_logs', 'currency_rates')
ORDER BY table_name;

-- Check RLS policies
SELECT 'RLS Policies:' as status, tablename, policyname
FROM pg_policies 
WHERE schemaname = 'public'
ORDER BY tablename, policyname;

-- Check indexes
SELECT 'Indexes created:' as status, indexname, tablename
FROM pg_indexes 
WHERE schemaname = 'public'
  AND tablename IN ('companies', 'departments', 'expense_categories', 'users', 'expenses', 'expense_approvals', 'audit_logs', 'currency_rates')
ORDER BY tablename, indexname;

-- Success message
SELECT '🎉 Database setup completed successfully!' as message;
