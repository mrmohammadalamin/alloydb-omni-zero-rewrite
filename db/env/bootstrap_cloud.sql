-- bootstrap_cloud.sql
-- Environment-specific ML endpoint binding for MANAGED GOOGLE CLOUD ALLOYDB.
-- Routes the exact same `public.generate_embedding(TEXT)` function to
-- Google Cloud Vertex AI `text-embedding-004` (768 dimensions).
-- Prerequisites on Cloud AlloyDB:
--   1. Instance flag `google_ml_integration.enable_model_support=on`
--   2. AlloyDB service agent granted `roles/aiplatform.user` IAM role.

-- Unified SQL function called by app code & seed scripts (ZERO code rewrites!)
CREATE OR REPLACE FUNCTION public.generate_embedding(input_text TEXT)
RETURNS vector(768)
LANGUAGE SQL
AS $$
    SELECT google_ml.embedding('text-embedding-004', input_text)::vector(768);
$$;
