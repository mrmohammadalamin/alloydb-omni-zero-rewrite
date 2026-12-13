-- bootstrap_cloud.sql
-- Environment-specific ML endpoint binding for MANAGED GOOGLE CLOUD ALLOYDB.
-- Routes the exact same `public.generate_embedding(TEXT)` function to
-- Google Cloud Vertex AI `text-embedding-004` (768 dimensions).
-- Prerequisite: AlloyDB service agent has the `roles/aiplatform.user` IAM role.

SET google_ml_integration.enable_model_support = 'on';

-- Unified SQL function called by app code & seed scripts (ZERO code rewrites!)
CREATE OR REPLACE FUNCTION public.generate_embedding(input_text TEXT)
RETURNS vector(768)
LANGUAGE SQL
AS $$
    SELECT google_ml.embedding('text-embedding-004', input_text)::vector(768);
$$;
