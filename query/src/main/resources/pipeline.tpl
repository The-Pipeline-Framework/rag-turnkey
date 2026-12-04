module org.pipelineframework.examples.rag.query
app "RAG Turnkey Query" via rest on compute

bind <tpf.embedding.EmbeddingRequest> = java org.pipelineframework.connector.embedding.EmbeddingRequest
bind <tpf.embedding.EmbeddingResult> = java org.pipelineframework.connector.embedding.EmbeddingResult
bind <tpf.vector.VectorSearchRequest> = java org.pipelineframework.connector.vector.VectorSearchRequest
bind <tpf.vector.VectorSearchResult> = java org.pipelineframework.connector.vector.VectorSearchResult

java org.pipelineframework.examples.rag.query
  bind QuestionEmbeddingRequestService
  bind VectorSearchRequestService
  bind RetrievedContextService
  bind ValidateCitationsService

connector embedder = embedding.query.ollama@1 (model = "nomic-embed-text", dimensions = 768)
connector vectors = vector.store.pgvector@1 (dimensions = 768)
connector answer-model = llm.query@1 (model = "qwen3:8b")

java org.pipelineframework.examples.rag.query.domain
  record Question
    questionId: string
    text:       string

  record RetrievedChunk
    sourceId: string
    chunkId:  string
    excerpt:  string
    score:    float32

  record RetrievedContext
    questionId: string
    question:   string
    chunks:     list<RetrievedChunk>

  record AnswerDraft
    text:          string
    citedChunkIds: list<string>

  record AnswerCandidate
    questionId: string
    question:   string
    chunks:     list<RetrievedChunk>
    draft:      AnswerDraft

  record Citation
    sourceId: string
    chunkId:  string
    excerpt:  string

  record Answer
    text:      string
    citations: list<Citation>

pipeline of Answer: main
  prepare Question using QuestionEmbeddingRequestService
    as "Prepare embedding"
  query EmbeddingRequest using embedder.embed@1 (capture = [itemId, text])
    as "Embed question"
  prepare EmbeddingResult using VectorSearchRequestService
    as "Prepare vector search"
  query VectorSearchRequest using vectors.search@1 (capture = [queryId, queryText, values, limit])
    as "Search vectors"
  build VectorSearchResult using RetrievedContextService
    as "Build retrieved context"
  query RetrievedContext using answer-model.decide@1 (
    capture = [questionId, question, chunks],
    config = (
      instructions = "Answer only from retrieved chunks. Return concise text and cite only supplied chunkId values.",
      completion = (field = draft, questionId = questionId, question = question, chunks = chunks)
    )
  )
    as "Draft answer"
  validate AnswerCandidate using ValidateCitationsService
    as "Validate citations"
