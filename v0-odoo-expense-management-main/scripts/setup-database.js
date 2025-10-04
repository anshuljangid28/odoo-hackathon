const { createClient } = require('@supabase/supabase-js')
const fs = require('fs')
const path = require('path')

// Load environment variables
require('dotenv').config({ path: '.env.local' })

const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL
const supabaseServiceKey = process.env.SUPABASE_SERVICE_ROLE_KEY

if (!supabaseUrl || !supabaseServiceKey) {
  console.error('Missing Supabase environment variables')
  process.exit(1)
}

const supabase = createClient(supabaseUrl, supabaseServiceKey, {
  auth: {
    autoRefreshToken: false,
    persistSession: false
  }
})

async function setupDatabase() {
  try {
    console.log('🚀 Setting up database schema...')
    
    // Read the SQL schema file
    const schemaPath = path.join(__dirname, '..', 'supabase-schema.sql')
    const schema = fs.readFileSync(schemaPath, 'utf8')
    
    // Split the schema into individual statements
    const statements = schema
      .split(';')
      .map(stmt => stmt.trim())
      .filter(stmt => stmt.length > 0 && !stmt.startsWith('--'))
    
    console.log(`📝 Found ${statements.length} SQL statements to execute`)
    
    // Execute each statement
    for (let i = 0; i < statements.length; i++) {
      const statement = statements[i]
      if (statement.trim()) {
        console.log(`⏳ Executing statement ${i + 1}/${statements.length}...`)
        
        const { error } = await supabase.rpc('exec_sql', { 
          sql: statement + ';' 
        })
        
        if (error) {
          console.warn(`⚠️  Warning executing statement ${i + 1}:`, error.message)
        } else {
          console.log(`✅ Statement ${i + 1} executed successfully`)
        }
      }
    }
    
    console.log('🎉 Database setup completed!')
    
    // Test the setup by creating a sample company
    console.log('🧪 Testing database setup...')
    
    const { data: testCompany, error: testError } = await supabase
      .from('companies')
      .insert([{
        name: 'Test Company',
        currency: 'USD',
        admin_id: '00000000-0000-0000-0000-000000000000' // Dummy UUID
      })
      .select()
      .single()
    
    if (testError) {
      console.warn('⚠️  Test insert failed (this might be expected):', testError.message)
    } else {
      console.log('✅ Database test successful')
      
      // Clean up test data
      await supabase
        .from('companies')
        .delete()
        .eq('id', testCompany.id)
    }
    
  } catch (error) {
    console.error('❌ Database setup failed:', error)
    process.exit(1)
  }
}

// Alternative approach using direct SQL execution
async function setupDatabaseDirect() {
  try {
    console.log('🚀 Setting up database schema (direct approach)...')
    
    // Read the SQL schema file
    const schemaPath = path.join(__dirname, '..', 'supabase-schema.sql')
    const schema = fs.readFileSync(schemaPath, 'utf8')
    
    // Execute the entire schema at once
    const { error } = await supabase.rpc('exec', { sql: schema })
    
    if (error) {
      console.error('❌ Schema execution failed:', error)
      process.exit(1)
    }
    
    console.log('🎉 Database setup completed!')
    
  } catch (error) {
    console.error('❌ Database setup failed:', error)
    process.exit(1)
  }
}

// Run the setup
if (require.main === module) {
  setupDatabase().catch(console.error)
}

module.exports = { setupDatabase, setupDatabaseDirect }
