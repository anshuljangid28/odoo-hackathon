"use client"

import { createContext, useContext, useState, useEffect, type ReactNode } from "react"
import { supabase } from "./supabase"
import { userService, companyService } from "./supabase-service"
import type { User, Company } from "./types-enhanced"
import { sanitizeInput, validateEmail, validatePassword } from "./validation"

interface AuthContextType {
  user: User | null
  company: Company | null
  isLoading: boolean
  login: (email: string, password: string) => Promise<boolean>
  signup: (email: string, password: string, name: string, companyName: string) => Promise<boolean>
  signupWithCompany: (email: string, password: string, name: string, companyData: Partial<Company>) => Promise<boolean>
  logout: () => Promise<void>
  updateUser: (user: User) => Promise<void>
}

const AuthContext = createContext<AuthContextType | undefined>(undefined)

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(null)
  const [company, setCompany] = useState<Company | null>(null)
  const [isLoading, setIsLoading] = useState(true)

  useEffect(() => {
    // Check for existing session
    const checkSession = async () => {
      try {
        const { data: { session } } = await supabase.auth.getSession()
        
        if (session?.user) {
          await loadUserData(session.user.id)
        }
      } catch (error) {
        console.error('Error checking session:', error)
      } finally {
        setIsLoading(false)
      }
    }

    checkSession()

    // Listen for auth changes
    const { data: { subscription } } = supabase.auth.onAuthStateChange(
      async (event, session) => {
        if (session?.user) {
          await loadUserData(session.user.id)
        } else {
          setUser(null)
          setCompany(null)
        }
        setIsLoading(false)
      }
    )

    return () => subscription.unsubscribe()
  }, [])

  const loadUserData = async (userId: string) => {
    try {
      const userData = await userService.getUserById(userId)
      if (userData) {
        setUser(userData)
        
        // Load company data
        const companyData = await companyService.getCompanyById(userData.company_id)
        if (companyData) {
          setCompany(companyData)
        }
      }
    } catch (error) {
      console.error('Error loading user data:', error)
    }
  }

  const login = async (email: string, password: string): Promise<boolean> => {
    try {
      if (!validateEmail(email)) {
        throw new Error("Invalid email format")
      }

      const sanitizedEmail = sanitizeInput(email).toLowerCase()

      const { data, error } = await supabase.auth.signInWithPassword({
        email: sanitizedEmail,
        password: password,
      })

      if (error) {
        console.error('Login error:', error.message)
        return false
      }

      if (data.user) {
        await loadUserData(data.user.id)
        return true
      }

      return false
    } catch (error) {
      console.error('Login error:', error)
      return false
    }
  }

  const signup = async (email: string, password: string, name: string, companyName: string): Promise<boolean> => {
    try {
      if (!validateEmail(email)) {
        throw new Error("Invalid email format")
      }

      const passwordValidation = validatePassword(password)
      if (!passwordValidation.valid) {
        throw new Error(passwordValidation.message)
      }

      const sanitizedEmail = sanitizeInput(email).toLowerCase()
      const sanitizedName = sanitizeInput(name)
      const sanitizedCompanyName = sanitizeInput(companyName)

      if (!sanitizedName || !sanitizedCompanyName) {
        throw new Error("Name and company name are required")
      }

      // Create auth user
      const { data: authData, error: authError } = await supabase.auth.signUp({
        email: sanitizedEmail,
        password: password,
      })

      if (authError) {
        console.error('Signup auth error:', authError.message)
        return false
      }

      if (!authData.user) {
        return false
      }

      // Create company
      const companyData = await companyService.createCompany({
        name: sanitizedCompanyName,
        currency: "USD",
        admin_id: authData.user.id,
      })

      if (!companyData) {
        throw new Error("Failed to create company")
      }

      // Create user profile
      const userData = await userService.createUser({
        id: authData.user.id,
        email: sanitizedEmail,
        name: sanitizedName,
        role: "admin",
        company_id: companyData.id,
        created_at: new Date().toISOString(),
      })

      if (!userData) {
        throw new Error("Failed to create user profile")
      }

      setUser(userData)
      setCompany(companyData)

      return true
    } catch (error) {
      console.error('Signup error:', error)
      return false
    }
  }

  const signupWithCompany = async (email: string, password: string, name: string, companyData: Partial<Company>): Promise<boolean> => {
    try {
      if (!validateEmail(email)) {
        throw new Error("Invalid email format")
      }

      const passwordValidation = validatePassword(password)
      if (!passwordValidation.valid) {
        throw new Error(passwordValidation.message)
      }

      const sanitizedEmail = sanitizeInput(email).toLowerCase()
      const sanitizedName = sanitizeInput(name)

      if (!sanitizedName || !companyData.name) {
        throw new Error("Name and company name are required")
      }

      // Create auth user
      const { data: authData, error: authError } = await supabase.auth.signUp({
        email: sanitizedEmail,
        password: password,
      })

      if (authError) {
        console.error('Signup auth error:', authError.message)
        return false
      }

      if (!authData.user) {
        return false
      }

      // Create company with enhanced data
      const newCompany = await companyService.createCompany({
        name: companyData.name,
        currency: companyData.currency || "USD",
        country: companyData.country || "United States",
        admin_id: authData.user.id,
      })

      if (!newCompany) {
        throw new Error("Failed to create company")
      }

      // Create user profile
      const userData = await userService.createUser({
        id: authData.user.id,
        email: sanitizedEmail,
        name: sanitizedName,
        role: "admin",
        company_id: newCompany.id,
        created_at: new Date().toISOString(),
      })

      if (!userData) {
        throw new Error("Failed to create user profile")
      }

      setUser(userData)
      setCompany(newCompany)

      return true
    } catch (error) {
      console.error('Signup with company error:', error)
      return false
    }
  }

  const logout = async () => {
    try {
      await supabase.auth.signOut()
      setUser(null)
      setCompany(null)
    } catch (error) {
      console.error('Logout error:', error)
    }
  }

  const updateUser = async (updatedUser: User) => {
    try {
      const updated = await userService.updateUser(updatedUser.id, updatedUser)
      setUser(updated)
    } catch (error) {
      console.error('Update user error:', error)
    }
  }

  return (
    <AuthContext.Provider value={{ user, company, isLoading, login, signup, signupWithCompany, logout, updateUser }}>
      {children}
    </AuthContext.Provider>
  )
}

export function useAuth() {
  const context = useContext(AuthContext)
  if (context === undefined) {
    throw new Error("useAuth must be used within an AuthProvider")
  }
  return context
}
