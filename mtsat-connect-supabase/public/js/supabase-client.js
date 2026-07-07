// ========================================================================
// ตั้งค่า Supabase ตรงนี้ (หาได้จาก Supabase Dashboard > Project Settings > API)
// ========================================================================
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = "https://pslxyixdgunvbwnuknqb.supabase.co";
const SUPABASE_ANON_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBzbHh5aXhkZ3VudmJ3bnVrbnFiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM0MDYwMzYsImV4cCI6MjA5ODk4MjAzNn0.AevjZ1BWCSSnUOoBb073HyTPv4J8j9JqBjWipJ4SSVg";


export const supabase = createClient(SUPABASE_URL, SUPABASE_ANON_KEY);

// bucket names ตามที่ตั้งไว้ใน Storage (ดูขั้นตอนใน README)
export const PUBLIC_BUCKET = "public-media";
export const SECRET_BUCKET = "secret-files";
