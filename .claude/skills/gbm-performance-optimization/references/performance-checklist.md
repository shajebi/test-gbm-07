# Performance Checklist

Reference checklist for the `gbm-performance-optimization` skill. Use as a systematic guide during performance analysis -- every item should be evaluated against evidence, not assumed.

## Loading Performance

- [ ] Critical rendering path minimized (inline critical CSS, defer non-critical)
- [ ] Largest Contentful Paint (LCP) under budget (< 2.5s good, < 4.0s needs improvement)
- [ ] First Contentful Paint (FCP) under budget (< 1.8s good, < 3.0s needs improvement)
- [ ] Time to First Byte (TTFB) under budget (< 800ms good, < 1800ms needs improvement)
- [ ] Render-blocking resources eliminated or deferred
- [ ] Above-the-fold content loads without waiting for below-fold resources
- [ ] Preload hints for critical resources (`<link rel="preload">`)
- [ ] DNS prefetch for third-party origins (`<link rel="dns-prefetch">`)
- [ ] HTTP/2 or HTTP/3 enabled for multiplexed requests
- [ ] Compression enabled (Brotli preferred, gzip fallback)

## Runtime Performance

- [ ] Interaction to Next Paint (INP) under budget (< 200ms good, < 500ms needs improvement)
- [ ] No long tasks blocking main thread (> 50ms tasks broken up)
- [ ] Heavy computation offloaded to Web Workers or server
- [ ] Input handlers debounced/throttled where appropriate
- [ ] Virtualized lists for large datasets (> 100 items)
- [ ] Animation runs on compositor thread (transform/opacity only, no layout triggers)
- [ ] No forced synchronous layouts (read-then-write DOM batching)
- [ ] requestAnimationFrame for visual updates, not setTimeout/setInterval
- [ ] Memory leaks prevented: event listeners cleaned up, subscriptions cancelled
- [ ] No unnecessary re-renders (React.memo, useMemo, useCallback where measured)

## Network Optimization

- [ ] API requests batched where possible (no sequential waterfalls)
- [ ] GraphQL queries request only needed fields (no over-fetching)
- [ ] REST endpoints return only required data (sparse fieldsets or dedicated DTOs)
- [ ] Prefetch predictable next-page data during idle time
- [ ] Service Worker caching for offline-capable assets
- [ ] CDN configured for static assets with appropriate cache headers
- [ ] API responses include cache-control headers with measured TTLs
- [ ] Stale-while-revalidate for non-critical data freshness
- [ ] WebSocket or SSE for real-time data instead of polling
- [ ] Request deduplication for concurrent identical requests

## Database Queries

- [ ] No N+1 queries: batch loading (DataLoader, eager loading, JOINs) for related data
- [ ] Indexes exist for all WHERE, JOIN, and ORDER BY columns in hot-path queries
- [ ] No `SELECT *` in production code -- only required columns
- [ ] Query result sets bounded (LIMIT clause, cursor pagination)
- [ ] Slow query logging enabled with threshold set
- [ ] Connection pool sized for expected concurrency (not too large, not too small)
- [ ] Read replicas used for read-heavy query patterns
- [ ] Prepared statements used for repeated query patterns
- [ ] Transaction scope minimized (no long-held locks)
- [ ] Database migrations tested for lock duration on large tables

## Caching

- [ ] Cache layers identified: browser, CDN, application, database query cache
- [ ] Cache invalidation strategy explicit for each layer (TTL, event-driven, version-based)
- [ ] Cache keys are deterministic and collision-free
- [ ] Shared caches partitioned by tenant/user where required
- [ ] Cache warming strategy for cold-start scenarios
- [ ] Cache hit rate monitoring in place
- [ ] Graceful degradation when cache is unavailable
- [ ] No cache stampede risk (single-flight, lock, or probabilistic early expiry)
- [ ] Serialization format efficient for cache payloads (not full ORM objects)
- [ ] Cache size bounded with eviction policy (LRU, LFU, TTL)

## Image and Media

- [ ] Modern image formats used (WebP with JPEG/PNG fallback, AVIF where supported)
- [ ] Responsive images with srcset and sizes attributes
- [ ] Lazy loading for below-fold images (`loading="lazy"`)
- [ ] Image dimensions specified to prevent CLS
- [ ] SVG used for icons and simple graphics (not PNG/JPEG)
- [ ] Video: poster image set, preload="metadata" not preload="auto"
- [ ] Image CDN or transformation service for on-the-fly resizing
- [ ] Maximum image dimensions enforced at upload time

## Bundle Size

- [ ] Route-level code splitting for SPAs
- [ ] Dynamic imports for heavy libraries loaded on interaction
- [ ] Tree shaking verified (no barrel imports defeating dead code elimination)
- [ ] Bundle analyzer run to identify largest dependencies
- [ ] Duplicate dependencies resolved (only one version of shared libraries)
- [ ] Source maps external (not shipped to production)
- [ ] CSS purged of unused rules
- [ ] Font subsetting for non-Latin character sets

## Monitoring and Observability

- [ ] Real User Monitoring (RUM) for Core Web Vitals
- [ ] Synthetic monitoring for critical user journeys
- [ ] Performance budgets enforced in CI (bundle size, Lighthouse scores)
- [ ] Slow endpoint alerting with p50/p95/p99 thresholds
- [ ] Database query performance tracked (slow query log, APM)
- [ ] Cache hit/miss ratio tracked per cache layer
- [ ] Error rate tracked alongside latency (errors are fast but not good)
- [ ] Performance regression detection between deployments
