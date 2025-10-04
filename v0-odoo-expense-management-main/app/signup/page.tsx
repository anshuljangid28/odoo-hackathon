"use client"

import React from "react"
import { CompanySignupFallback } from "@/components/company-signup-fallback"
import Link from "next/link"
import { useRouter } from "next/navigation"

export default function SignupPage() {
  const router = useRouter()

  const handleCompanyCreated = (company: any, admin: any) => {
    console.log('Company created:', company)
    console.log('Admin created:', admin)
  }

  const handleSignupComplete = () => {
    router.push('/login')
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-gray-50 py-12 px-4 sm:px-6 lg:px-8">
      <div className="w-full max-w-4xl space-y-6">
        <CompanySignupFallback
          onCompanyCreated={handleCompanyCreated}
          onSignupComplete={handleSignupComplete}
        />
        
        <div className="text-center">
          <span className="text-muted-foreground">Already have an account? </span>
          <Link href="/login" className="text-primary hover:underline font-medium">
            Sign in
          </Link>
        </div>
      </div>
    </div>
  )
}