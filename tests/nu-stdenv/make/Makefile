# A package for the phases that run make: each target leaves a file that says so.
built:
	echo $(FIRST) $(SECOND) > built
check: built
	touch checked
install: built
	mkdir -p $(prefix)
	cp built $(prefix)
	if test -e checked; then cp checked $(prefix); fi
installcheck:
	test -e $(prefix)/built
	touch $(prefix)/install-checked
dist:
	tar czf source.tar.gz Makefile
.PHONY: check install installcheck dist
