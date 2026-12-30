#!/bin/bash
#
# vim: ft=bash
#
# tar j: bz does pack slightly better (3%) but sometimes even worse than gz and runs a bit slower
# tar J: xz does pack better (7-15%) but is very slow
# all compressions do not manage to deduplicate similar files properly, though.

uname -a;

cd /boot || exit;

select a in vmlinuz-*;
do
	b="${a#vmlinuz-}";
	t="${1:-.}/$b";
	ADD=()
	for a in /boot/firmware/ /boot/grub/ /boot/efi/ /boot/.x
	do [ -e "$a" ] && ADD+=("$a"); done;
	tar cvfz "$t.tmp" -- "/lib/modules/$b/" "${ADD[@]}" /boot/*-"$b"* &&
	sync "$t.tmp" &&
	tar Cdfz / "$t.tmp" &&
	mv -v --backup=t "$t.tmp" "$t.tgz";
done

