# KosmiK Airly OS (and Ultra): the tools Airly builds itself (httpx, naabu, katana, dnsx, amass, feroxbuster,
# sqlmap, NetExec and more) live in their own folder, so their names never clash with system ones.
case ":${PATH}:" in
    *:/usr/libexec/airly/security/bin:*) ;;
    *) PATH="${PATH}:/usr/libexec/airly/security/bin" ;;
esac
