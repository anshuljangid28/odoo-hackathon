# Supabase Integration Setup

This guide will help you integrate your Odoo Expense Management System with Supabase.

## Prerequisites

- Supabase project created
- Supabase URL and API keys (already provided)
- Node.js and pnpm installed

## Setup Steps

### 1. Database Schema Setup

You have two options to set up the database schema:

#### Option A: Using Supabase Dashboard (Recommended)

1. Go to your Supabase project dashboard
2. Navigate to **SQL Editor**
3. Copy the contents of `supabase-migration.sql`
4. Paste and run the SQL script
5. Verify that all tables are created successfully

#### Option B: Using the Setup Script

```bash
# Install dotenv for environment variables
pnpm add dotenv

# Run the setup script
node scripts/setup-database.js
```

### 2. Environment Variables

The environment variables are already configured in `.env.local`:

```env
NEXT_PUBLIC_SUPABASE_URL=https://jifrguuujnsjtdltuxjj.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
SUPABASE_SERVICE_ROLE_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
```

### 3. Switch to Supabase Authentication

To use Supabase authentication instead of localStorage, update your `app/layout.tsx`:

```tsx
// Change this line:
import { AuthProvider } from "@/lib/auth-context"

// To this:
import { AuthProvider } from "@/lib/auth-context-supabase"
```

### 4. Update Components to Use Supabase Services

Replace localStorage operations with Supabase service calls in your components:

```tsx
// Instead of localStorage operations:
const expensesData = localStorage.getItem("expenses")
const expenses: Expense[] = expensesData ? JSON.parse(expensesData) : []

// Use Supabase service:
import { expenseService } from "@/lib/supabase-service"
const expenses = await expenseService.getExpensesByUser(user.id)
```

### 5. Test the Integration

1. Restart your development server:
   ```bash
   pnpm dev
   ```

2. Open `http://localhost:3000`
3. Try creating a new account (this will create a user in Supabase)
4. Test creating expenses, approvals, etc.

## Database Tables Created

The following tables will be created:

- `companies` - Company information
- `users` - User profiles (extends auth.users)
- `departments` - Company departments
- `expense_categories` - Expense categories
- `expenses` - Expense records
- `expense_approvals` - Approval workflow
- `audit_logs` - Audit trail
- `currency_rates` - Currency conversion rates

## Row Level Security (RLS)

All tables have Row Level Security enabled with appropriate policies:

- Users can only see data from their own company
- Users can only manage their own expenses
- Approvers can see expenses they need to approve
- Admins have full access within their company

## Authentication Flow

1. User signs up → Creates auth user + user profile + company
2. User logs in → Supabase handles authentication
3. User data is loaded from the database
4. All operations use Supabase client with RLS

## Troubleshooting

### Common Issues

1. **"relation does not exist"** - Run the migration SQL script
2. **"permission denied"** - Check RLS policies
3. **"invalid JWT"** - Verify your API keys
4. **"user not found"** - Check if user profile exists in the users table

### Debugging

Enable Supabase logging:

```tsx
// In your Supabase client configuration
const supabase = createClient(url, key, {
  auth: {
    debug: true
  }
})
```

### Check Database

Visit your Supabase dashboard → Table Editor to verify:
- Tables are created
- Data is being inserted
- RLS policies are working

## Next Steps

1. Test all functionality with Supabase
2. Update remaining components to use Supabase services
3. Add error handling for network issues
4. Consider adding real-time subscriptions for live updates
5. Set up email templates for notifications

## Production Considerations

- Set up proper backup strategies
- Configure email templates
- Set up monitoring and alerts
- Consider rate limiting
- Review RLS policies for security
