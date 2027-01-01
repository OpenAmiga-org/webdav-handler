/* webdav-handler version; tools/build_os4.sh bumps WDV_REVISION. */
#ifndef WDV_VERSION_H
#define WDV_VERSION_H

#define WDV_VERSION  0
#define WDV_REVISION 44
#define WDV_DATE     "1.1.2027"

#define WDV_STR2(x) #x
#define WDV_STR(x)  WDV_STR2(x)
/* builds made off the main branch are betas (tools/build_os4.sh) */
#ifdef WDV_BETA
#define WDV_BETA_STR " beta"
#else
#define WDV_BETA_STR ""
#endif

#define WDV_VERNUM  WDV_STR(WDV_VERSION) "." WDV_STR(WDV_REVISION)
#define WDV_VERS    "webdav-handler " WDV_VERNUM WDV_BETA_STR
#define WDV_VERSTAG "\0$VER: webdav-handler " WDV_VERNUM " (" WDV_DATE ")" WDV_BETA_STR

#endif
