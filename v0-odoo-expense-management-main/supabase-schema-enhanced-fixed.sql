-- =====================================================
-- ENHANCED SUPABASE SCHEMA FOR EXPENSE MANAGEMENT (FIXED)
-- =====================================================
-- Enhanced schema based on detailed requirements
-- Fixed column name issues and compatibility

-- Enable necessary extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =====================================================
-- 1. CORE TABLES
-- =====================================================

-- Create companies table with country support
CREATE TABLE IF NOT EXISTS companies (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  country TEXT NOT NULL DEFAULT 'US',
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

-- Create users table with enhanced fields
CREATE TABLE IF NOT EXISTS users (
  id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
  email TEXT NOT NULL,
  name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('employee', 'manager', 'admin')),
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  department_id UUID REFERENCES departments(id) ON DELETE SET NULL,
  manager_id UUID REFERENCES users(id) ON DELETE SET NULL,
  is_manager_approver BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create expenses table with enhanced fields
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
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  expense_date DATE NOT NULL DEFAULT CURRENT_DATE,
  merchant_name TEXT,
  approval_flow_id UUID
);

-- Add approval_flow_id foreign key constraint if approval_flows table exists
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'approval_flows') THEN
    ALTER TABLE expenses ADD CONSTRAINT fk_expenses_approval_flow 
    FOREIGN KEY (approval_flow_id) REFERENCES approval_flows(id) ON DELETE SET NULL;
  END IF;
END $$;

-- Create expense_lines table for multiple line items
CREATE TABLE IF NOT EXISTS expense_lines (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  expense_id UUID REFERENCES expenses(id) ON DELETE CASCADE,
  description TEXT NOT NULL,
  amount DECIMAL(10,2) NOT NULL,
  category_id UUID REFERENCES expense_categories(id) ON DELETE SET NULL,
  line_date DATE NOT NULL DEFAULT CURRENT_DATE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create approval_flows table
CREATE TABLE IF NOT EXISTS approval_flows (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create approval_steps table
CREATE TABLE IF NOT EXISTS approval_steps (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  flow_id UUID REFERENCES approval_flows(id) ON DELETE CASCADE,
  order_index INTEGER NOT NULL,
  approver_role TEXT CHECK (approver_role IN ('manager', 'admin')),
  approver_id UUID REFERENCES users(id) ON DELETE CASCADE,
  is_required BOOLEAN DEFAULT TRUE,
  can_escalate BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create approval_conditions table for conditional flows
CREATE TABLE IF NOT EXISTS approval_conditions (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  flow_id UUID REFERENCES approval_flows(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('percentage', 'specific_approver', 'hybrid')),
  percentage DECIMAL(5,2),
  specific_approver_id UUID REFERENCES users(id) ON DELETE CASCADE,
  hybrid_percentage DECIMAL(5,2),
  hybrid_approver_id UUID REFERENCES users(id) ON DELETE CASCADE,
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
  step_id UUID REFERENCES approval_steps(id) ON DELETE SET NULL,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create escalation_rules table
CREATE TABLE IF NOT EXISTS escalation_rules (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  trigger_after_hours INTEGER NOT NULL DEFAULT 24,
  escalate_to_role TEXT CHECK (escalate_to_role IN ('manager', 'admin')),
  escalate_to_user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create audit_logs table
CREATE TABLE IF NOT EXISTS audit_logs (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  entity_type TEXT NOT NULL CHECK (entity_type IN ('expense', 'user', 'company', 'approval', 'escalation')),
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

-- Create notification_settings table
CREATE TABLE IF NOT EXISTS notification_settings (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  email_notifications BOOLEAN DEFAULT TRUE,
  push_notifications BOOLEAN DEFAULT TRUE,
  approval_reminders BOOLEAN DEFAULT TRUE,
  status_updates BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create expense_templates table
CREATE TABLE IF NOT EXISTS expense_templates (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  company_id UUID REFERENCES companies(id) ON DELETE CASCADE,
  category_id UUID REFERENCES expense_categories(id) ON DELETE CASCADE,
  default_amount DECIMAL(10,2),
  description TEXT,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- =====================================================
-- 2. INDEXES FOR PERFORMANCE
-- =====================================================

CREATE INDEX IF NOT EXISTS idx_expenses_user_id ON expenses(user_id);
CREATE INDEX IF NOT EXISTS idx_expenses_company_id ON expenses(company_id);
CREATE INDEX IF NOT EXISTS idx_expenses_status ON expenses(status);
CREATE INDEX IF NOT EXISTS idx_expenses_created_at ON expenses(created_at);
CREATE INDEX IF NOT EXISTS idx_expenses_expense_date ON expenses(expense_date);
CREATE INDEX IF NOT EXISTS idx_expense_lines_expense_id ON expense_lines(expense_id);
CREATE INDEX IF NOT EXISTS idx_expense_approvals_expense_id ON expense_approvals(expense_id);
CREATE INDEX IF NOT EXISTS idx_expense_approvals_approver_id ON expense_approvals(approver_id);
CREATE INDEX IF NOT EXISTS idx_approval_steps_flow_id ON approval_steps(flow_id);
CREATE INDEX IF NOT EXISTS idx_approval_conditions_flow_id ON approval_conditions(flow_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_entity ON audit_logs(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_users_company_id ON users(company_id);
CREATE INDEX IF NOT EXISTS idx_users_manager_id ON users(manager_id);
CREATE INDEX IF NOT EXISTS idx_escalation_rules_company_id ON escalation_rules(company_id);

-- =====================================================
-- 3. ROW LEVEL SECURITY (RLS) POLICIES
-- =====================================================

-- Enable RLS on all tables
ALTER TABLE companies ENABLE ROW LEVEL SECURITY;
ALTER TABLE departments ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE approval_flows ENABLE ROW LEVEL SECURITY;
ALTER TABLE approval_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE approval_conditions ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE escalation_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE currency_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE notification_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_templates ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view their company" ON companies;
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
CREATE POLICY "Users can view their company" ON companies
  FOR SELECT USING (id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage their company" ON companies
  FOR ALL USING (admin_id = auth.uid());

-- Departments policies
CREATE POLICY "Users can view departments in their company" ON departments
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage departments" ON departments
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin'));

-- Categories policies
CREATE POLICY "Users can view categories in their company" ON expense_categories
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage categories" ON expense_categories
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin'));

-- Users policies
CREATE POLICY "Users can view company users" ON users
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Users can update own profile" ON users
  FOR UPDATE USING (id = auth.uid());

CREATE POLICY "Admins can manage users" ON users
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin'));

-- Expenses policies
CREATE POLICY "Users can view own expenses" ON expenses
  FOR SELECT USING (user_id = auth.uid() OR company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role IN ('admin', 'manager')));

CREATE POLICY "Users can create own expenses" ON expenses
  FOR INSERT WITH CHECK (user_id = auth.uid());

CREATE POLICY "Users can update own expenses" ON expenses
  FOR UPDATE USING (user_id = auth.uid());

CREATE POLICY "Managers can update expenses they can approve" ON expenses
  FOR UPDATE USING (id IN (SELECT expense_id FROM expense_approvals WHERE approver_id = auth.uid() AND status = 'pending'));

-- Expense lines policies
CREATE POLICY "Users can view expense lines for their expenses" ON expense_lines
  FOR SELECT USING (expense_id IN (SELECT id FROM expenses WHERE user_id = auth.uid() OR company_id IN (SELECT company_id FROM users WHERE id = auth.uid())));

CREATE POLICY "Users can manage expense lines for their expenses" ON expense_lines
  FOR ALL USING (expense_id IN (SELECT id FROM expenses WHERE user_id = auth.uid()));

-- Approval flows policies
CREATE POLICY "Users can view company approval flows" ON approval_flows
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage approval flows" ON approval_flows
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin'));

-- Approval steps policies
CREATE POLICY "Users can view company approval steps" ON approval_steps
  FOR SELECT USING (flow_id IN (SELECT id FROM approval_flows WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid())));

CREATE POLICY "Admins can manage approval steps" ON approval_steps
  FOR ALL USING (flow_id IN (SELECT id FROM approval_flows WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin')));

-- Approval conditions policies
CREATE POLICY "Users can view company approval conditions" ON approval_conditions
  FOR SELECT USING (flow_id IN (SELECT id FROM approval_flows WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid())));

CREATE POLICY "Admins can manage approval conditions" ON approval_conditions
  FOR ALL USING (flow_id IN (SELECT id FROM approval_flows WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin')));

-- Expense approvals policies
CREATE POLICY "Users can view relevant approvals" ON expense_approvals
  FOR SELECT USING (
    expense_id IN (SELECT id FROM expenses WHERE user_id = auth.uid()) OR
    approver_id = auth.uid() OR
    expense_id IN (SELECT id FROM expenses WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid()))
  );

CREATE POLICY "Approvers can manage their approvals" ON expense_approvals
  FOR ALL USING (approver_id = auth.uid());

-- Other policies
CREATE POLICY "Users can view company audit logs" ON audit_logs
  FOR SELECT USING (user_id IN (SELECT id FROM users WHERE company_id IN (SELECT company_id FROM users WHERE id = auth.uid())));

CREATE POLICY "Anyone can view currency rates" ON currency_rates
  FOR SELECT USING (true);

CREATE POLICY "Users can manage own notification settings" ON notification_settings
  FOR ALL USING (user_id = auth.uid());

CREATE POLICY "Users can view company expense templates" ON expense_templates
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage expense templates" ON expense_templates
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin'));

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
  expense_user_id UUID;
  approver_role TEXT;
  is_manager_approver BOOLEAN;
BEGIN
  -- Get expense user and approver details
  SELECT e.user_id, u.role, u.is_manager_approver
  INTO expense_user_id, approver_role, is_manager_approver
  FROM expenses e
  JOIN users u ON u.id = approver_id
  WHERE e.id = expense_id;
  
  -- Can't approve own expenses
  IF expense_user_id = approver_id THEN
    RETURN FALSE;
  END IF;
  
  -- Check if user has approval role
  IF approver_role NOT IN ('manager', 'admin') THEN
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
  
  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to check if expense needs escalation
CREATE OR REPLACE FUNCTION check_escalation_needed(expense_id UUID, escalation_hours INTEGER)
RETURNS BOOLEAN AS $$
DECLARE
  submitted_at TIMESTAMP WITH TIME ZONE;
BEGIN
  SELECT e.submitted_at INTO submitted_at
  FROM expenses e
  WHERE e.id = expense_id;
  
  IF submitted_at IS NULL THEN
    RETURN FALSE;
  END IF;
  
  RETURN (NOW() - submitted_at) > INTERVAL '1 hour' * escalation_hours;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to get approval progress
CREATE OR REPLACE FUNCTION get_approval_progress(expense_id UUID)
RETURNS DECIMAL AS $$
DECLARE
  total_approvers INTEGER;
  approved_count INTEGER;
BEGIN
  -- Get total required approvers from approval flow
  SELECT COUNT(*)
  INTO total_approvers
  FROM approval_steps aps
  JOIN expenses e ON e.approval_flow_id = aps.flow_id
  WHERE e.id = expense_id AND aps.is_required = TRUE;
  
  -- Get approved count
  SELECT COUNT(*)
  INTO approved_count
  FROM expense_approvals ea
  WHERE ea.expense_id = expense_id AND ea.status = 'approved';
  
  IF total_approvers = 0 THEN
    RETURN 100;
  END IF;
  
  RETURN (approved_count::DECIMAL / total_approvers::DECIMAL) * 100;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- 5. TRIGGERS FOR AUTOMATION
-- =====================================================

-- Drop existing triggers if they exist
DROP TRIGGER IF EXISTS expense_audit_trigger ON expenses;
DROP TRIGGER IF EXISTS approval_audit_trigger ON expense_approvals;

-- Drop existing functions if they exist
DROP FUNCTION IF EXISTS create_expense_audit_log();
DROP FUNCTION IF EXISTS create_approval_audit_log();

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
-- 6. VIEWS FOR COMMON QUERIES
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
  e.expense_date,
  e.merchant_name,
  e.receipt_url,
  u.name as user_name,
  u.email as user_email,
  u.role as user_role,
  c.name as category_name,
  d.name as department_name,
  comp.name as company_name,
  comp.currency as company_currency,
  af.name as approval_flow_name,
  get_approval_progress(e.id) as approval_progress
FROM expenses e
JOIN users u ON e.user_id = u.id
LEFT JOIN expense_categories c ON e.category_id = c.id
LEFT JOIN departments d ON e.department_id = d.id
JOIN companies comp ON e.company_id = comp.id
LEFT JOIN approval_flows af ON e.approval_flow_id = af.id;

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
-- 7. SAMPLE DATA INSERTION
-- =====================================================

-- Insert default expense categories (only if companies exist)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM companies LIMIT 1) THEN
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
  END IF;
END $$;

-- Insert default departments (only if companies exist)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM companies LIMIT 1) THEN
    INSERT INTO departments (name, company_id) VALUES 
      ('Engineering', (SELECT id FROM companies LIMIT 1)),
      ('Sales', (SELECT id FROM companies LIMIT 1)),
      ('Marketing', (SELECT id FROM companies LIMIT 1)),
      ('HR', (SELECT id FROM companies LIMIT 1)),
      ('Finance', (SELECT id FROM companies LIMIT 1)),
      ('Operations', (SELECT id FROM companies LIMIT 1)),
      ('Customer Support', (SELECT id FROM companies LIMIT 1))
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

-- Success message
SELECT '🎉 Enhanced database setup completed successfully!' as message;
