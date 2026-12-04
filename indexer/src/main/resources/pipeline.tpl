module org.pipelineframework.examples.rag.indexer
app "RAG Turnkey Indexer" via local on compute

bind DocumentFile = java org.pipelineframework.blocks.document.DocumentFile
bind ExtractedDocument = java org.pipelineframework.blocks.document.ExtractedDocument
bind <tpf.embedding.EmbeddingRequest> = java org.pipelineframework.connector.embedding.EmbeddingRequest
bind <tpf.embedding.EmbeddingResult> = java org.pipelineframework.connector.embedding.EmbeddingResult
bind <tpf.vector.VectorUpsertRequest> = java org.pipelineframework.connector.vector.VectorUpsertRequest
bind <tpf.vector.VectorUpsertResult> = java org.pipelineframework.connector.vector.VectorUpsertResult

java org.pipelineframework.examples.rag.indexer
  bind DocumentObjectMapper
  bind ChunkDocumentService
  bind ChunkEmbeddingRequestService
  bind VectorUpsertRequestService
  bind VectorUpsertCommandIdGenerator
  bind IndexReceiptService

connector local-files = filesystem.objects@1
connector embedder = embedding.query.ollama@1 (model = "nomic-embed-text", dimensions = 768)
connector vectors = vector.store.pgvector@1 (dimensions = 768)

source document-inbox = object.filesystem (
  binding  = "local-files",
  root     = "./inbox",
  prefix   = "",
  include  = ["*.txt", "*.md", "*.pdf", "*.docx"],
  poll     = (enabled = true, interval = 2s, batchSize = 25),
  identity = (fields = [provider, container, key, etag]),
  payload  = (mode = reference)
)

use block org.pipelineframework.document/document-text-extraction

java org.pipelineframework.examples.rag.indexer.domain
  record Chunk
    sourceId: string
    chunkId:  string
    content:  string
    index:    int32

  record IndexReceipt
    sourceId: string
    chunks:   int32

pipeline of IndexReceipt: main
  from document-inbox via DocumentObjectMapper
  pipeline DocumentFile using document-text-extraction
    as "Extract document text"
  chunk ExtractedDocument using ChunkDocumentService
    as "Chunk document"
  prepare Chunk* using ChunkEmbeddingRequestService
    as "Prepare embedding"
  query EmbeddingRequest* using embedder.embed@1 (capture = [itemId, text])
    as "Embed chunk"
  prepare EmbeddingResult* using VectorUpsertRequestService
    as "Prepare vector upsert"
  command VectorUpsertRequest* using vectors.upsert@1 (
    id = VectorUpsertCommandIdGenerator,
    duplicates = return_recorded,
    config = ()
  )
    as "Upsert vector"
  build VectorUpsertResult* using IndexReceiptService
    as "Build index receipt"
