-- bootstrap_local.sql
-- Environment-specific ML endpoint binding for LOCAL OFFLINE AlloyDB Omni.
-- Registers a local Ollama container (`http://ollama:11434/api/embeddings`)
-- running `nomic-embed-text` (768 dimensions) and exposes the unified
-- `public.generate_embedding(TEXT)` function used identically by the app.

CREATE OR REPLACE FUNCTION public.local_embedding_input_transform(
    model_id VARCHAR(100),
    input_text TEXT
)
RETURNS JSON
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN json_build_object(
        'model', 'nomic-embed-text',
        'prompt', input_text
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.local_embedding_output_transform(
    model_id VARCHAR(100),
    response_json JSON
)
RETURNS REAL[]
LANGUAGE plpgsql
AS $$
DECLARE
    transformed_output REAL[];
BEGIN
    SELECT ARRAY(
        SELECT json_array_elements_text(response_json->'embedding')
    )::REAL[] INTO transformed_output;

    RETURN transformed_output;
END;
$$;

-- Idempotently register the local model endpoint inside google_ml_integration
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM google_ml.model_info_view WHERE model_id = 'local_embedding'
    ) THEN
        CALL google_ml.create_model(
            model_id => 'local_embedding',
            model_request_url => 'http://ollama:11434/api/embeddings',
            model_provider => 'custom',
            model_type => 'text_embedding',
            model_qualified_name => 'nomic-embed-text',
            model_in_transform_fn => 'public.local_embedding_input_transform',
            model_out_transform_fn => 'public.local_embedding_output_transform'
        );
    END IF;
EXCEPTION
    WHEN undefined_table THEN
        -- Fallback if model_info_view is absent on older Omni builds: drop & recreate safely
        BEGIN
            CALL google_ml.drop_model('local_embedding');
        EXCEPTION WHEN OTHERS THEN NULL;
        END;
        CALL google_ml.create_model(
            model_id => 'local_embedding',
            model_request_url => 'http://ollama:11434/api/embeddings',
            model_provider => 'custom',
            model_type => 'text_embedding',
            model_qualified_name => 'nomic-embed-text',
            model_in_transform_fn => 'public.local_embedding_input_transform',
            model_out_transform_fn => 'public.local_embedding_output_transform'
        );
END $$;

-- Unified SQL function called by app code & seed scripts (ZERO code rewrites!)
CREATE OR REPLACE FUNCTION public.generate_embedding(input_text TEXT)
RETURNS vector(768)
LANGUAGE SQL
AS $$
    SELECT google_ml.embedding('local_embedding', input_text)::vector(768);
$$;
