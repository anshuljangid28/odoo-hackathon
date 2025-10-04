-- =====================================================
-- SUPABASE CLEANUP SCRIPT
-- =====================================================
-- Run this first if you're getting policy conflicts
-- This will clean up existing policies and objects

-- Drop all existing policies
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

-- Drop existing triggers
DROP TRIGGER IF EXISTS expense_audit_trigger ON expenses;
DROP TRIGGER IF EXISTS approval_audit_trigger ON expense_approvals;

-- Drop existing functions
DROP FUNCTION IF EXISTS create_expense_audit_log();
DROP FUNCTION IF EXISTS create_approval_audit_log();
DROP FUNCTION IF EXISTS get_user_company_id(UUID);
DROP FUNCTION IF EXISTS can_user_approve_expense(UUID, UUID);
DROP FUNCTION IF EXISTS get_required_approvers(DECIMAL);

-- Drop existing views
DROP VIEW IF EXISTS expense_details;
DROP VIEW IF EXISTS approval_details;
DROP VIEW IF EXISTS dashboard_stats;

-- Success message
SELECT '🧹 Cleanup completed! You can now run the main setup script.' as message;
