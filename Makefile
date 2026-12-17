# This Makefile is here for the convenience to be able to run make instead of task

all:
	@echo "\n-----------------------------------------------\n| This project uses 'task' instead of 'make'! |\n-----------------------------------------------\n" 1>&2

first=true
%:
	@if ${first}; then \
	  echo "\n-----------------------------------------------\n| This project uses 'task' instead of 'make'! |\n-----------------------------------------------\n" 1>&2; \
	  task ${MAKECMDGOALS} || true; \
	fi
	$(eval first=false)

.PHONY: % all
