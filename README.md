# مسلم | م — Muslim AI

Arabic-first Islamic AI assistant for Android, built with Flutter and a Cloudflare Workers backend.

**Developer:** Mohammed (@mouhamed_ma)  
**Support:** mouhamed.support@gmail.com  
**Telegram:** https://t.me/quran_maa

## Source package

The full source archive is published in this repository as `release/muslim-islamic-ai-source.tar.gz`. It includes:
- Flutter Android app
- Cloudflare Worker API and Durable Objects SQLite storage
- Arabic privacy policy and terms of use
- Android build workflow and configuration
- Worker smoke tests

## Backend

- API: https://qaf-islamic-api.mouhamed-support.workers.dev
- Privacy: https://qaf-islamic-api.mouhamed-support.workers.dev/privacy
- Terms: https://qaf-islamic-api.mouhamed-support.workers.dev/terms

## Important

Do not commit API keys, SMTP credentials, Android signing files, or real user data. Configure secrets in Cloudflare Worker settings only.

This app does not impose in-app Pro subscriptions or usage counters. External AI and infrastructure providers can still impose their own usage limits and charges.

See the Arabic documentation in the source archive for setup and known limitations.