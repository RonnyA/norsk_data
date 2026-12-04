/*	$Id: directives.c,v 1.11 2022/11/12 16:23:44 ragge Exp $	*/
/*
 * Copyright (c) 2022 Anders Magnusson (ragge@ludd.ltu.se).
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
 * OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
 * IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY DIRECT, INDIRECT,
 * INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT
 * NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
 * DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
 * THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 * (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
 * THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

#include <stdio.h>
#include <stddef.h>

#include "as.h"

static void wrvalue(struct direc *d);
static struct hshhdr *readsym(void);

#ifdef MD_WORD_ADDR
static void incdot(int type);
#else
#define	incdot(x)	cdot += x
#endif

/* classes of directives */
enum { DOTTDB, DOTBWLQ, DOTIDN, DOTGLOBL, DOTLOCAL, DOTFILL, DOTEE,
	DOTALIGN, DOTASCII, DOTSTABS, DOTFILE, DOTENTRY };

/*
 * ".entry name": the symbol that is the start address of the program,
 * and the symbol table entry that carries its name.  Both are filled
 * in by aoutsetup() (aout16.c), which knows the final address.
 */
struct symbol *entry_sym, *entry_stab;
int entry_lineno;	/* line of the .entry directive, for error messages */

/* dir-specific defines */ 
#define IDN_COMM	0
#define IDN_LCOMM	1
#define IDN_SET		2
#define EE_SPACE	0
#define EE_ORG		1
#define EE_ALIGN	2
#define ASCIZ		1
#define	STAB_S		0
#define	STAB_N		1
#define	STAB_D		2

struct direc direc[] = {
	{ HDRNAM(".text"), DOTTDB, SEG_TEXT },
	{ HDRNAM(".data"), DOTTDB, SEG_DATA },
	{ HDRNAM(".bss"),  DOTTDB, SEG_BSS },

	{ HDRNAM(".byte"), DOTBWLQ, DIR_BYTE },
	{ HDRNAM(".word"), DOTBWLQ, DIR_WORD },
	{ HDRNAM(".int"),  DOTBWLQ, DIR_INT },
	{ HDRNAM(".long"), DOTBWLQ, DIR_LONG },
	{ HDRNAM(".quad"), DOTBWLQ, DIR_QUAD },

	{ HDRNAM(".comm"), DOTIDN, IDN_COMM },
	{ HDRNAM(".lcomm"), DOTIDN, IDN_LCOMM },
	{ HDRNAM(".set"),  DOTIDN, IDN_SET },

	{ HDRNAM(".space"), DOTEE, EE_SPACE },
	{ HDRNAM(".org"), DOTEE, EE_ORG },
	{ HDRNAM(".align"), DOTEE, EE_ALIGN, },

	{ HDRNAM(".globl"), DOTGLOBL, 0 },
	{ HDRNAM(".local"), DOTLOCAL, 0 },
	{ HDRNAM(".fill"), DOTFILL, 0 },
	{ HDRNAM(".ascii"), DOTASCII, 0 },
	{ HDRNAM(".asciz"), DOTASCII, ASCIZ },

	{ HDRNAM(".stabs"), DOTSTABS, STAB_S },
	{ HDRNAM(".stabn"), DOTSTABS, STAB_N },
	{ HDRNAM(".stabd"), DOTSTABS, STAB_D },

	{ HDRNAM(".file"), DOTFILE, 0 },

	{ HDRNAM(".entry"), DOTENTRY, 0 },
};
int ndirec = sizeof(direc) / sizeof(direc[0]);

/*
 * Just got a directive from the input stream.
 */
void
p1_direc(struct direc *d)
{
	struct symbol *sp;
	struct hshhdr *h, *h2;
	struct expr *e;
	int n, n2, i;
	char *c;

	h = &d->hhdr;
	switch (d->class) {
	case DOTBWLQ:
		do {
			tmpwri(h->num);
			e = p1_rdexpr();
			p1_wrexpr(e);
			incdot(d->type);
		} while ((n = tok_get()) == ',');
		tok_unget(n);
		break;

	case DOTASCII:
		for (;;) {
			tok_acpt(STRING);
			dotascii(d->type, yylval.str);
			if (tok_peek() != ',')
				break;
			(void)tok_get();
		}
		break;

	case DOTGLOBL:
		sp = (void *)readsym();
		sp->flsdi |= SYM_GLOBAL;
		break;

	case DOTLOCAL:
		sp = (void *)readsym();
		sp->flsdi &= ~SYM_GLOBAL;
		/*
		 * Record that `.local' was explicitly applied so a later
		 * `.comm' sees the intent and routes to the local-BSS
		 * path instead of emitting a global common (UNDF|EXT).
		 * PCC emits the sequence `.local L535; .comm L535, N'
		 * for compiler-internal temp storage; without this flag
		 * the `.comm' would clobber `.local' and the linker
		 * would merge conflicting sizes across files (size 1 in
		 * machdep2 vs size 128 in sys_generic, same name).
		 */
		sp->flsdi |= SYM_LOCAL;
		break;

	case DOTFILE:
		/*
		 * .file "filename"
		 * Update current source file and emit N_SO STABS entry.
		 * This allows the symbol table to track which source file
		 * generated the following code -- essential for multi-file
		 * debugging with srcmap.
		 *
		 * The name is the high-level source (a compiler writes
		 * .file "X.PLNC"); the line numbers in the stabs lines
		 * that follow count lines of that source. cinfile and
		 * lineno are not changed: they count lines of the file
		 * being assembled, for error messages and the -am map
		 * ("file:line -> address"). Setting lineno to 0 here made
		 * every map line and error line after a .file too early
		 * by the line number of the .file directive.
		 */
		tok_acpt(STRING);
		c = strsave(yylval.str);
		gflag_so_emitted = 0;	/* force new N_SO on next instruction */
		/* Emit N_SO directly so it appears even without -ag */
		sp = symstabs(c);
		aoutstabs(sp, 0x64, 0, 0, cdot);	/* N_SO */
		sp->sub = cursub;
		gflag_so_emitted = 1;
		break;

	case DOTENTRY:
		/*
		 * .entry name
		 * Says which symbol is the start address of the program.
		 * The symbol must get its value in this file; it may be
		 * defined before or after this line.  Nothing is written
		 * to the temp file: the address is not known before the
		 * whole file is read, so aoutsetup() puts it in the
		 * header (a_entry) and in a symbol table entry of type
		 * N_MAIN that holds the name.  The place of that entry in
		 * the symbol table is taken here, where the line stands.
		 * The directive does not make the symbol global; use
		 * .globl for that.
		 */
		if (entry_sym != NULL) {
			error(".entry given twice");
			(void)readsym();
			break;
		}
		entry_sym = (void *)readsym();
		entry_stab = symstabs(entry_sym->hname);
		entry_lineno = lineno;
		break;

	case DOTSTABS:
		tmpwri(h->num);
		c = NULL;
		if (d->type == STAB_S) {
			tok_acpt(STRING);
			c = strsave(yylval.str);
			tok_acpt(',');
		}
		sp = symstabs(c);
		tmpwri(sp->hnum);
		{
			int stab_type = 0;
			for (i = 0; i < 3; i++) {
				tok_acpt(NUMBER);
				tmpwri(yylval.val);
				if (i == 0)
					stab_type = yylval.val;
				if (i != 2)
					tok_acpt(',');
			}
			/* Compiler emitted .stabs/.stabn: suppress all
			 * auto-stabs so assembly-level N_SLINE entries
			 * don't interleave with C-level ones. */
			gflag_compiler_stabs = 1;
			/* Also suppress auto-N_SO if compiler emitted
			 * N_SO/N_SOL so it doesn't overwrite the C
			 * source filename with the assembly filename. */
			if (stab_type == 0x64 || stab_type == 0x84)
				gflag_so_emitted = 1;
		}

		if (d->type != STAB_D) {
			tok_acpt(',');
			p1_wrexpr(p1_rdexpr());
		}
		break;

	case DOTTDB:
		n = 0;
		if (tok_peek() != DELIM)
			n = absval(p1_rdexpr());
		p1_setseg(h->name, n);
		break;

	case DOTIDN:
		/* .set/.comm/.lcomm */
		h2 = readsym();
		tok_acpt(',');
		e = p1_rdexpr();
		tmpwri(h->num);
		tmpwri(h2->num);
		{
		int dtype = d->type;  /* local copy; do not mutate table */
		if (dtype == IDN_SET) {
			sp = (void *)h2;
			if (sp->sub != NULL)
				error("symbol redefined");
			sp->flsdi |= SYM_DEFINED;
			sp->val = absval(expcopy(e));
		} else if (dtype == IDN_COMM) {
			sp = (void *)h2;
			if (sp->flsdi & SYM_LOCAL) {
				/*
				 * `.local X' preceded this `.comm X, N'.
				 * Treat exactly like `.lcomm X, N' by
				 * falling through to the IDN_LCOMM code
				 * below.  Without this, PCC's
				 * `.local X; .comm X, N' sequence would
				 * still emit a global common (N_UNDF|N_EXT),
				 * leaking a compiler-internal temp into the
				 * linker's external namespace and causing
				 * conflicting-size warnings across files.
				 */
				dtype = IDN_LCOMM;  /* re-route */
			} else {
				/*
				 * Common symbol: emit as N_UNDF|N_EXT with
				 * value = size.  The linker merges duplicates
				 * and allocates BSS for the largest instance.
				 */
				n = absval(expcopy(e));
				sp->flsdi |= SYM_GLOBAL | SYM_COMM;
				sp->val = n;
			}
		}
		if (dtype == IDN_LCOMM) {
			struct seg *bseg;
			struct subseg *bsub;

			sp = (void *)h2;
			n = absval(expcopy(e));

			/* find or create BSS subseg 0 */
			bseg = getseg(SEG_BSS);
			for (bsub = bseg->sub; bsub; bsub = bsub->next)
				if (bsub->subnum == 0)
					break;
			if (bsub == NULL) {
				bsub = xcmalloc(sizeof(struct subseg));
				bsub->subnum = 0;
				bsub->segnum = SEG_BSS;
				bsub->next = bseg->sub;
				bseg->sub = bsub;
			}

			sp->flsdi |= SYM_DEFINED;
			sp->sub = bsub;
			sp->val = bsub->dot;
			bsub->dot += n;
			sp->flsdi &= ~SYM_GLOBAL;
		}
		}  /* close local dtype scope */
		p1_wrexpr(e);
		break;

	case DOTEE:
		/* .org/.space */
		tmpwri(h->num);
		n = absval(p1_rdexpr());
		n2 = 0;
		if (tok_peek() == ',') {
			tok_acpt(',');
			n2 = absval(p1_rdexpr());
		}
		tmpwri(n);
		tmpwri(n2);
		if (d->type == EE_ORG) {
			cdot = n;
		} else if (d->type == EE_SPACE) {/* .space */
			cdot += n;
		} else if (d->type == EE_ALIGN) {
			cdot = ROUNDUP(cdot, n);
		}
		break;

	default:
		aerror("%s: unhandled directive", h->name);
	}
}

void
p2_direc(struct direc *d)
{
	void (*wrsz)(int);
	struct symbol *sp;
	int n, n2, n3, val;

	wrsz = MD_NBPWD == 1 ? owbyte : ow2byte;
	switch (d->class) {
	case DOTBWLQ:
		wrvalue(d);
		break;

	case DOTEE:
		n = tmprd();
		n2 = tmprd();
		if (d->type == EE_SPACE) {
			while (n-- > 0)
				(*wrsz)(n2);
		} else if (d->type == EE_ORG) {
			if (n < cdot)
				error(".org goes backwards: %d < %d", n, cdot);
			while (n > cdot)
				(*wrsz)(n2);
		} else
			error("p2 DOTEE");
		break;

	case DOTIDN:
		if (d->type == IDN_SET) {
			sp = (void *)symget(tmprd());
			sp->val = absval(p2_rdexpr());
		} else {
			/* .comm/.lcomm - skip temp data */
			(void)tmprd();
			(void)p2_rdexpr();
		}
		break;

	case DOTSTABS:
		sp = (struct symbol *)symget(tmprd());
		n = tmprd();	/* type */
		n2 = tmprd();	/* other */
		n3 = tmprd();	/* desc */
		val = cdot;
		if (d->type != STAB_D) {
			struct eval evv;
			int type = expres(&evv, p2_rdexpr());
			if (type == EVT_ABS)
				val = evv.val;
			else if (type == EVT_SEG)
				val = evv.sp->val;
			else
				error("bad stabs type");
		}
		aoutstabs(sp, n, n2, n3, val);
		/* Suppress auto-N_SO if compiler already emitted source info */
		if (n == 0x64 || n == 0x84)	/* N_SO or N_SOL */
			gflag_so_emitted = 1;
		break;

	default:
		error("p2_direc: bad class %d", d->class);
	}
}

/*
 * pass2:
 * Write a given value, eventual contained together with a relocation.
 */
void
wrvalue(struct direc *d)
{
	struct eval ev;
	mdptr_t val;
	int t;

	t = expres(&ev, p2_rdexpr());

	/* let target add relocation (and relocation word) if needed */
	if (t != EVT_ABS)
		md_reloc(d, &ev);
	val = ev.val;

	/* Write value to output file */
	switch (d->type) {
	case 1:
		owbyte(val);
		break;

	case 2:
		ow2byte(val);
		break;

	case 4:
		ow4byte(val);
		break;

	default:
		aerror("wrvalue");
	}
}

/*
 * Get a symbol and return it.
 */
static struct hshhdr *
readsym(void)
{
	struct hshhdr *hh;
	int t;

	if ((t = tok_get()) == DIREC || t == INSTR)
		hh = symlookup(yylval.hdr->name, SYM_ID);
	else if (t == STRING)	/* a quoted name: "5INIT" */
		hh = symquoted(yylval.str);
	else
		hh = yylval.hdr;
	return hh;
}

#if 0
/*
 * Fill a block of "rep" count of "size" size with "fill" values.
 */
void
dotfill(int rep, int size, int fill)
{
	int o;

	/* sanity */
	for (o = 0; o < 5; o++)
		if (size == tysizes[o])
			break;
	if (o == 5)
		error(".fill bad size %d", fill);
	tmpwri(DOTFILL);
	tmpwri(rep);
	tmpwri(size);
	tmpwri(fill);
	cdot += size * rep;
}
#endif


static int byteno;

static void
wrb(int ch)
{
	tmpwri(byteno);
	tmpwri(NUMBER);
	tmpwri(ch);
	incdot(1);
}

void
dotascii(int t, char *s)
{
	if (byteno == 0)
		byteno = symlookup(".byte", SYM_DIR)->num;

	while (*s)
		wrb(esccon(&s));
	if (t == ASCIZ)
		wrb(0);
}

#ifdef MD_WORD_ADDR
#if MD_NBPWD != 2
#error fix incdot
#endif

void
incdot(int type)
{
	switch (type) {
	case 1: /* byte */
		if (cursub->odd)
			cdot++; 
		cursub->odd ^= 1;
		break;
	case 2: /* word */
		cdot++;
		break;
	case 4: /* long */
		cdot += 2;
		break;
	default:
		error("incdot %d", type);
	}	
}			
#endif
