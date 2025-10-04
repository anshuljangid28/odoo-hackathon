-- =====================================================
-- QUICK SUPABASE SETUP - RUN THIS FIRST
-- =====================================================
-- Copy and paste this entire script into your Supabase SQL Editor
-- This will set up the basic database structure

-- Enable extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. Create companies table
CREATE TABLE IF NOT EXISTS companies (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  admin_id UUID REFERENCES auth.users(id) ON DELETE CASCADE
);

-- 2. Create departments table
CREATE TABLE IF NOT EXISTS departments (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  manager_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. Create expense_categories table
CREATE TABLE IF NOT EXISTS expense_categories (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 4. Create users table (extends auth.users)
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

-- 5. Create expenses table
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

-- 6. Create expense_approvals table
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

-- 7. Create audit_logs table
CREATE TABLE IF NOT EXISTS audit_logs (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  entity_type TEXT NOT NULL CHECK (entity_type IN ('expense', 'user', 'company', 'approval')),
  entity_id UUID NOT NULL,
  action TEXT NOT NULL,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  timestamp TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  details JSONB
);

-- 8. Create currency_rates table
CREATE TABLE IF NOT EXISTS currency_rates (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  from_currency TEXT NOT NULL,
  to_currency TEXT NOT NULL,
  rate DECIMAL(10,6) NOT NULL,
  last_updated TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 9. Create indexes for performance
CREATE INDEX IF NOT EXISTS idx_expenses_user_id ON expenses(user_id);
CREATE INDEX IF NOT EXISTS idx_expenses_company_id ON expenses(company_id);
CREATE INDEX IF NOT EXISTS idx_expenses_status ON expenses(status);
CREATE INDEX IF NOT EXISTS idx_expense_approvals_expense_id ON expense_approvals(expense_id);
CREATE INDEX IF NOT EXISTS idx_users_company_id ON users(company_id);

-- 10. Enable Row Level Security
ALTER TABLE companies ENABLE ROW LEVEL SECURITY;
ALTER TABLE departments ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE currency_rates ENABLE ROW LEVEL SECURITY;

-- 11. Create basic RLS policies
-- Companies
CREATE POLICY "Users can view their company" ON companies
  FOR SELECT USING (id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage company" ON companies
  FOR ALL USING (admin_id = auth.uid());

-- Users
CREATE POLICY "Users can view company users" ON users
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Users can update own profile" ON users
  FOR UPDATE USING (id = auth.uid());

CREATE POLICY "Admins can manage users" ON users
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director')));

-- Expenses
CREATE POLICY "Users can view own expenses" ON expenses
  FOR SELECT USING (user_id = auth.uid() OR company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director', 'finance', 'manager')));

CREATE POLICY "Users can create own expenses" ON expenses
  FOR INSERT WITH CHECK (user_id = auth.uid());

CREATE POLICY "Users can update own expenses" ON expenses
  FOR UPDATE USING (user_id = auth.uid());

-- Departments
CREATE POLICY "Users can view company departments" ON departments
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage departments" ON departments
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director')));

-- Categories
CREATE POLICY "Users can view company categories" ON expense_categories
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage categories" ON expense_categories
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director')));

-- Approvals
CREATE POLICY "Users can view relevant approvals" ON expense_approvals
  FOR SELECT USING (
    expense_id IN (SELECT id FROM expenses WHERE user_id = auth.uid()) OR
    approver_id = auth.uid() OR
    expense_id IN (SELECT id FROM expenses WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'director', 'finance', 'manager')))
  );

CREATE POLICY "Approvers can manage approvals" ON expense_approvals
  FOR ALL USING (approver_id = auth.uid());

-- Audit logs
CREATE POLICY "Users can view company audit logs" ON audit_logs
  FOR SELECT USING (user_id IN (SELECT id FROM users WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid())));

-- Currency rates
CREATE POLICY "Anyone can view currency rates" ON currency_rates
  FOR SELECT USING (true);

-- 12. Insert sample data (optional)
-- This will only work after you have at least one company
INSERT INTO expense_categories (name, company_id) VALUES 
  ('Meals', (SELECT id FROM companies LIMIT 1)),
  ('Transportation', (SELECT id FROM companies LIMIT 1)),
  ('Accommodation', (SELECT id FROM companies LIMIT 1)),
  ('Office Supplies', (SELECT id FROM companies LIMIT 1)),
  ('Travel', (SELECT id FROM companies LIMIT 1))
ON CONFLICT DO NOTHING;

INSERT INTO departments (name, company_id) VALUES 
  ('Engineering', (SELECT id FROM companies LIMIT 1)),
  ('Sales', (SELECT id FROM companies LIMIT 1)),
  ('Marketing', (SELECT id FROM companies LIMIT 1)),
  ('HR', (SELECT id FROM companies LIMIT 1)),
  ('Finance', (SELECT id FROM companies LIMIT 1))
ON CONFLICT DO NOTHING;

-- Success message
SELECT 'Database setup completed successfully! 🎉' as message;
