/**
 * OCR service for receipt scanning and data extraction
 * Uses browser-based OCR for demo (in production, use Tesseract.js or cloud OCR)
 */

import type { OCRResult } from "./types"

/**
 * Extract text and data from receipt image
 * Mock implementation for demo - in production, integrate with OCR.space, Google Vision, or AWS Textract
 */
export async function scanReceipt(imageFile: File): Promise<OCRResult> {
  // Simulate OCR processing delay
  await new Promise((resolve) => setTimeout(resolve, 1500))

  // Mock OCR result (in production, call real OCR API)
  const mockResult: OCRResult = {
    amount: Math.random() * 500 + 50, // Random amount between 50-550
    currency: "USD",
    date: new Date().toISOString().split("T")[0],
    merchant: ["Starbucks", "Amazon", "Uber", "Restaurant", "Hotel"][Math.floor(Math.random() * 5)],
    category: ["Meals", "Transportation", "Accommodation", "Office Supplies"][Math.floor(Math.random() * 4)],
    confidence: 0.85 + Math.random() * 0.15, // 85-100% confidence
  }

  return mockResult
}

/**
 * Validate receipt image file
 */
export function validateReceiptFile(file: File): { valid: boolean; message: string } {
  const maxSize = 5 * 1024 * 1024 // 5MB
  const allowedTypes = ["image/jpeg", "image/jpg", "image/png", "image/webp"]

  if (!allowedTypes.includes(file.type)) {
    return { valid: false, message: "Only JPEG, PNG, and WebP images are allowed" }
  }

  if (file.size > maxSize) {
    return { valid: false, message: "File size must be less than 5MB" }
  }

  return { valid: true, message: "File is valid" }
}
