# CampusVault rules
- Next.js App Router, TypeScript, Tailwind. Use proxy.ts, not middleware.ts.
- Supabase with @supabase/ssr and the publishable key only. Never use a secret or
service role key.
- On the server, check the user with supabase.auth.getClaims(). Never trust getSession()
for access control.
- The database already exists (docs/sql/001_schema.sql). Do not create, change or drop
tables or policies. Read that file for exact column names.
- Files go to the private Storage bucket "files" at path userId/randomUUID.pdf. Upload
from the browser, never through a Next.js route or server action.
- Only PDF, at most 10 MB. resources.kind is note or paper. exam_type is mid, end or
supplementary. status is pending, approved or rejected.
- Every page works on a 360 px wide phone and has loading, empty and error states. Show
friendly errors, never raw database messages.
- Make only the changes I ask for. Do not add packages without telling me. Run npm run
build at the end of every task and fix all errors.