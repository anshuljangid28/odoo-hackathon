-- =====================================================
-- ENHANCED SUPABASE MIGRATION SCRIPT
-- =====================================================
-- This script safely migrates existing database to enhanced schema
-- Handles missing columns and existing data

-- Enable necessary extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =====================================================
-- 1. CHECK AND ADD MISSING COLUMNS
-- =====================================================

-- Add expense_date column if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                 WHERE table_name = 'expenses' AND column_name = 'expense_date') THEN
    ALTER TABLE expenses ADD COLUMN expense_date DATE DEFAULT CURRENT_DATE;
  END IF;
END $$;

-- Add merchant_name column if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                 WHERE table_name = 'expenses' AND column_name = 'merchant_name') THEN
    ALTER TABLE expenses ADD COLUMN merchant_name TEXT;
  END IF;
END $$;

-- Add approval_flow_id column if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                 WHERE table_name = 'expenses' AND column_name = 'approval_flow_id') THEN
    ALTER TABLE expenses ADD COLUMN approval_flow_id UUID;
  END IF;
END $$;

-- Add is_manager_approver column to users if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                 WHERE table_name = 'users' AND column_name = 'is_manager_approver') THEN
    ALTER TABLE users ADD COLUMN is_manager_approver BOOLEAN DEFAULT FALSE;
  END IF;
END $$;

-- Add country column to companies if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                 WHERE table_name = 'companies' AND column_name = 'country') THEN
    ALTER TABLE companies ADD COLUMN country TEXT DEFAULT 'US';
  END IF;
END $$;

-- =====================================================
-- 2. CREATE NEW TABLES
-- =====================================================

-- Create expense_lines table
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

-- Create approval_conditions table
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
-- 3. ADD FOREIGN KEY CONSTRAINTS SAFELY
-- =====================================================

-- Add approval_flow_id foreign key if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.table_constraints 
                 WHERE constraint_name = 'fk_expenses_approval_flow') THEN
    ALTER TABLE expenses ADD CONSTRAINT fk_expenses_approval_flow 
    FOREIGN KEY (approval_flow_id) REFERENCES approval_flows(id) ON DELETE SET NULL;
  END IF;
END $$;

-- =====================================================
-- 4. CREATE INDEXES
-- =====================================================

CREATE INDEX IF NOT EXISTS idx_expenses_expense_date ON expenses(expense_date);
CREATE INDEX IF NOT EXISTS idx_expense_lines_expense_id ON expense_lines(expense_id);
CREATE INDEX IF NOT EXISTS idx_approval_steps_flow_id ON approval_steps(flow_id);
CREATE INDEX IF NOT EXISTS idx_approval_conditions_flow_id ON approval_conditions(flow_id);
CREATE INDEX IF NOT EXISTS idx_escalation_rules_company_id ON escalation_rules(company_id);

-- =====================================================
-- 5. ENABLE ROW LEVEL SECURITY
-- =====================================================

-- Enable RLS on new tables
ALTER TABLE expense_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE approval_flows ENABLE ROW LEVEL SECURITY;
ALTER TABLE approval_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE approval_conditions ENABLE ROW LEVEL SECURITY;
ALTER TABLE escalation_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE currency_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE notification_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense_templates ENABLE ROW LEVEL SECURITY;

-- =====================================================
-- 6. CREATE RLS POLICIES (WITH CLEANUP)
-- =====================================================

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view expense lines for their expenses" ON expense_lines;
DROP POLICY IF EXISTS "Users can manage expense lines for their expenses" ON expense_lines;
DROP POLICY IF EXISTS "Users can view company approval flows" ON approval_flows;
DROP POLICY IF EXISTS "Admins can manage approval flows" ON approval_flows;
DROP POLICY IF EXISTS "Users can view company approval steps" ON approval_steps;
DROP POLICY IF EXISTS "Admins can manage approval steps" ON approval_steps;
DROP POLICY IF EXISTS "Users can view company approval conditions" ON approval_conditions;
DROP POLICY IF EXISTS "Admins can manage approval conditions" ON approval_conditions;
DROP POLICY IF EXISTS "Anyone can view currency rates" ON currency_rates;
DROP POLICY IF EXISTS "Users can manage own notification settings" ON notification_settings;
DROP POLICY IF EXISTS "Users can view company expense templates" ON expense_templates;
DROP POLICY IF EXISTS "Admins can manage expense templates" ON expense_templates;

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

-- Other policies
CREATE POLICY "Anyone can view currency rates" ON currency_rates
  FOR SELECT USING (true);

CREATE POLICY "Users can manage own notification settings" ON notification_settings
  FOR ALL USING (user_id = auth.uid());

CREATE POLICY "Users can view company expense templates" ON expense_templates
  FOR SELECT USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid()));

CREATE POLICY "Admins can manage expense templates" ON expense_templates
  FOR ALL USING (company_id IN (SELECT company_id FROM users WHERE id = auth.uid() AND role = 'admin'));

-- =====================================================
-- 7. CREATE HELPER FUNCTIONS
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
-- 8. CREATE VIEWS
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
-- 9. INSERT SAMPLE DATA
-- =====================================================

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
SELECT '🎉 Enhanced database migration completed successfully!' as message;
