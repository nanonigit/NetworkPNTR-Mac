# Third-party inputs

Browser reference and API/navigation metadata: nanonigit/artex-global, pinned e75ae371ad777ffd1eecdd28d2781a6519b05591, AGPL-3.0. The repository uses the same license; upstream LICENSE retained.

Proof guest: Alpine v3.22 aarch64 linux-virt 6.12.114-r0 (GPL-2.0-only) and busybox-static 1.37.0-r20 (GPL-2.0-only), official dl-cdn.alpinelinux.org APKs, pinned SHA-256 in script/prepare_guest.py. Generated binaries are not committed. Package metadata and download URLs are retained in the artifact manifest.

Corresponding Alpine build recipes: https://gitlab.alpinelinux.org/alpine/aports/-/tree/6a0c60d347a1193d1d7ebb41a6e72dc0da1e8137/main/linux-lts and https://gitlab.alpinelinux.org/alpine/aports/-/tree/2e97d754a30d558f15524b8e422303c8a96832df/main/busybox . Required corresponding-source delivery and notices are distribution gates before any guest binary release.

Native Swift packages are pinned in `Package.resolved`. The application uses:

- [Model Context Protocol Swift SDK](https://github.com/modelcontextprotocol/swift-sdk/tree/0.12.1) 0.12.1. The repository is transitioning from MIT to Apache-2.0; individual files retain their applicable license headers. See the package's `LICENSE`.
- [swift-log](https://github.com/apple/swift-log/tree/1.17.0) 1.17.0 (Apache-2.0).
- [Textual](https://github.com/gonzalezreal/textual/tree/0.5.0) 0.5.0 (MIT), release commit `01b51875a5406eefc95f52a058cb059e7bc94dc4`. Its rendering path uses Foundation Markdown and a bundled Prism.js v1.29.0 tokenizer (MIT); answer-provided images are stripped before attachment resolution, so rendering does not fetch remote images.
- Transitive packages pinned in `Package.resolved`: EventSource 1.6.0 (MIT), swift-atomics 1.3.1 (Apache-2.0), swift-collections 1.7.6 (Apache-2.0), swift-concurrency-extras 1.4.3 (MIT), swift-nio 2.105.0 (Apache-2.0), swift-system 1.9.0 (Apache-2.0), and swiftui-math 0.1.0 (MIT).

The app continues to use Apple system frameworks for native UI and virtualization. Third-party package notices and corresponding source must be retained for binary distribution; the Release packaging acceptance gate verifies the final bundled notice set. No npm or pip packages run on the macOS host.

Backend acceptance guest adds Alpine PostgreSQL 16, Python 3, Node.js and CLI packages listed by exact installed version in guest/backend-packages.lock. The builder refuses a different installed package set. This lock records versions, not a full source archive or a complete legal notice bundle. No generated backend/system/state image is committed or distributed by Git. Before binary distribution, retain the installed package copyright/license notices and supply all corresponding sources required by their individual licenses. The pinned backend binary is a local artifact of the reviewed browser-source build, identified by digest and source commit in script/prepare_backend.py and generated manifests. Rebuilding a portable source-only release remains pending. Python guest helper code uses the standard library only; there is no pip requirements set or npm project in this native repository to audit.

A private local experiment uses the already-installed Docker Desktop GPL LinuxKit kernel 6.12.76, SHA-256 `35dc83e45a0cbf9a292469e902fd6a5f4db58c9ead47e69233b4197661795fc8`. Neither that binary nor its generated VM image is committed or distributed. This diagnostic does not invoke Docker at app runtime. It must not become a release input until its reproducible source build, exact configuration, notices and corresponding-source delivery are reviewed. The application source supports direct-root boot independently of this diagnostic input.
