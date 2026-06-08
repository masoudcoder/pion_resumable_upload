# Changelog

## 0.1.0

Initial release.

- Resumable, fault-tolerant chunked file uploads that emulate the resumable.js
  wire protocol for the Laravel `pion/laravel-chunk-upload` backend.
- Memory-efficient sliding-window file reads via `RandomAccessFile` (a fresh
  handle per chunk, so peak memory stays bounded regardless of file size).
- Correct chunk math for both `forceChunkSize` modes, exact-multiple sizes and
  zero-byte files.
- Concurrent chunk uploads with a configurable `simultaneousUploads` limit.
- `testChunks` `GET` pre-flight to skip chunks already on the server; chunks
  purged by the backend cleanup cron are re-verified and re-uploaded on resume.
- Exponential backoff with jitter and per-chunk retry classification (transient
  vs. permanent status codes).
- Filename sanitization and truncation to avoid the ext4 255-byte filename
  limit on the server.
- Stateless authentication via static headers and/or a per-request
  `authHeaderProvider` (so expiring bearer tokens can be refreshed mid-upload).
- Pause / resume / cancel with interruptible retry backoff.
- Pluggable `UploadStateStore` (in-memory implementation included) for resuming
  uploads after an app restart.
- `Dio`-based transport with a swappable `UploadTransport` interface.
