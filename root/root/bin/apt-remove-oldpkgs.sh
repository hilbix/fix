#!/bin/bash
#
# vim: ft=bash

cd /root || exit;

FILE="$(readlink -m .apt-show-versions)";

move()
{
	mv -v --backup=t -f "$FILE.$1" "$FILE.$2" || :;
}

[ "$FILE.out" -nt /var/cache/apt/pkgcache.bin ] || move out old;
[ -s "$FILE.out" ] || { LC_ALL=C.UTF-8 apt-show-versions > "$FILE.tmp" && move tmp out; } || exit;


. /etc/os-release || exit;

set -o pipefail;

murx()
{
	grep -v ' not installed$' "$FILE.out" |
	grep -v "/${VERSION_CODENAME}[ -]" || exit;
}

[ -f "$FILE.state" ] || touch "$FILE.state" || exit;

# Readin current state
declare -A LINE ACT HIDE SELS HAVE;
while	read -r act line;
do
	HAVE["$line"]=1;
	ACT["$line"]="${act%%:*}";
	act="${act#*:}";
	HIDE["$line"]="${act%%:*}";
	act="${act#*:}";
	SELS["$line"]="${act%%:*}";
done < "$FILE.state";

# readin current packages
PKGS=();
while	read -r line;
do
	p="${line%%:*}";
	PKGS+=("$p");
	LINE["$p"]="$line";
	HAVE["$line"]=1;
done < <(murx | sort);

update-state()
{
	for l in "${!HAVE[@]}"; do printf '%s %s\n' "${ACT["$l"]}:${HIDE["$l"]}:${SELS["$l"]}" "$l"; done | sort > "$FILE.tmp" || exit;
	cmp -s "$FILE.tmp" "$FILE.state" || mv -f --exchange -- "$FILE.tmp" "$FILE.state" || exit;
}

fork-shell()
{
	debian_chroot="$*" script /dev/null -e 0<&1 & b=$!; trap 'kill -1 "$b"' 0; wait "$b";
#	r=$?; echo "retval=$r" >&2; return $r;
}

commit()
{
	LIST=()
	for m in "${PKGS[@]}";
	do
		l="${LINE["$m"]}";
		case "${ACT["$l"]}" in
		(DEL)	LIST+=("$m" "ACT $l" $1);
		esac;
	done;
	if [ 0 = "${#LIST[@]}" ]
	then
		t="nothing to commit" && return;
		printf '\n(%s)\n\n' "$t";
		return 1;
	fi
	del="$(whiptail --separate-output --topleft --title "$[${#LIST[@]}/3] to remove:" --checklist '' 0 0 0 -- "${LIST[@]}" 3>&1 1>&2 2>&3)" || return;

	[ -z "$del" ] && return;
	mapfile -t dels <<<"$del" || exit;
	set -x;
	apt-get remove "${dels[@]}" || exit;
}

# assemble the menu
while	MENU=();
	hidden=0;
	for m in "${PKGS[@]}";
	do
		l="${LINE["$m"]}";
		[ -n "${HIDE["$l"]}" ] && let ++hidden || MENU+=("$m" "${ACT["$l"]:-:NEW:} $l" "${SELS["$l"]:-OFF}");
	done;

	trap reset 0;
	sel="$(whiptail --separate-output --topleft --checklist "${#PKGS[@]} non ${VERSION_CODENAME} packages ($hidden hidden):" 0 0 0 -- "${MENU[@]}" 3>&1 1>&2 2>&3)";
do
	trap '' 0;
	sels=();
	[ -z "$sel" ] || mapfile -t sels <<<"$sel" || exit;

	# update the state
	unset SELS;
	declare -A SELS;
	for a in "${sels[@]}"; do SELS["${LINE["$a"]}"]=ON; done;
	update-state;

	# do the submenu
	t="${#sels[@]} entries";
	while	trap reset 0;
		act="$(whiptail --topleft --title "$t" --menu "${sels[*]}" 0 0 0 Info 'about the packages' List 'files of the packages' Del "${#sels[@]} packages" Keep 'this packages installed' Shell 'call a subshell' Hide 'selected packages' Unhide 'all packages' All 'select all packages' None 'unselect all packages' Commit 'remove packages marked DEL' 3>&1 1>&2 2>&3)";
	do
		trap '' 0;
		case "$act" in
		(Info)		{ dpkg -l "${sels[@]}"; apt-cache show "${sels[@]}"; } | less;;
		(List)		dpkg -L "${sels[@]}" | less;;
		(Del|Keep)	for m in "${sels[@]}"; do ACT["${LINE["$m"]}"]="${act^^}"; done; update-state;;
#		(Try)		dpkg -L "${sels[@]}" | grep bin/ | less;;
		(Shell)		fork-shell "${sels[*]}" && continue;;
		(All)		for m in "${PKGS[@]}"; do SELS["${LINE["$m"]}"]=ON; done;;	# no update-state here yet
		(None)		unset SELS; declare -A SELS;;					# no update-state here yet
		(Hide)		for a in "${!SELS[@]}"; do HIDE["$a"]=h; done; update-state;;
		(Unhide)	unset HIDE; declare -A HIDE;;					# no update-state here yet
		(Commit)	commit ON && exec "$0";;
		(*)		t="Unknown $act"; continue;;
		esac;
		break;
	done;
done;
commit OFF;
murx;
trap '' 0;

