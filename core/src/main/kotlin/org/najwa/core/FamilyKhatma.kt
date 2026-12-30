package org.najwa.core

import java.nio.charset.StandardCharsets
import java.time.LocalDate
import java.util.Base64
import java.util.UUID

/**
 * A khatma shared by a family or friends: thirty juz among its people. It travels only inside a link that its people send
 * one another; there is no server, so each phone knows what the last link it opened said.
 */
data class FamilyKhatma(
    val id: String, val name: String, val shares: List<Share>,
    /** The day it is meant to end, if one was chosen. */
    val end: LocalDate? = null,
    val done: Set<Int> = emptySet(),
    /** Which share is this phone's, and the pages of it read here. */
    val mine: Int? = null, val read: Set<Int> = emptySet(),
) {
    data class Share(val name: String, val juz: List<Int>)

    val myJuz get() = mine?.let {shares.getOrNull(it)?.juz}.orEmpty()
    /** Pages of this phone's share still to read. */
    val left get() = (myJuz.filter {it !in done}.flatMap {juzPages(it)}.toSet()-read).sorted()
    val complete get() = done.size==30
    fun isDone(share: Int) = shares.getOrNull(share)?.juz?.all {it in done}==true

    fun marked(page: Int): FamilyKhatma {
        val pages=read+page
        return copy(read=pages,done=done+myJuz.filter {j->juzPages(j).all {it in pages}})
    }
    fun unmarked(page: Int) = if(page !in read) this else copy(read=read-page,done=done-myJuz.filter {page in juzPages(it)}.toSet())
    /** A juz finished elsewhere, or reported by someone, set or cleared by hand. */
    fun withJuz(juz: Int, on: Boolean) = when {
        juz !in 1..30 -> this
        on -> copy(done=done+juz)
        else -> copy(done=done-juz,read=read-juzPages(juz).toSet())
    }
    /** What another phone knows is added to what this one knows; nothing finished is lost. */
    fun merged(other: FamilyKhatma): FamilyKhatma {
        if(other.id!=id) return this
        val me=mine?.let {shares.getOrNull(it)}
        // The same person, even if the order changed.
        val place=me?.let {m->other.shares.indexOf(m).takeIf {it>=0} ?: other.shares.indexOfFirst {it.name==m.name}.takeIf {it>=0}}
        return copy(name=other.name,end=other.end,shares=other.shares,done=done+other.done,mine=place,read=if(place==null) emptySet() else read)
    }
    /** Another khatma with the same people, each taking the share after theirs. */
    fun nextRound() = FamilyKhatma(newId(),name,shares.indices.map {Share(shares[it].name,shares[(it+1)%shares.size].juz)},mine=mine)
    val isValid: Boolean get() =
        id.length in 6..40 && id.all {it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9'} && name.isNotEmpty() && name.length<=60 &&
            shares.size in 1..30 && shares.all {it.name.isNotEmpty() && it.name.length<=40 && it.juz.isNotEmpty()} &&
            // Every juz once.
            shares.flatMap {it.juz}.sorted()==(1..30).toList() && done.all {it in 1..30}
    /** A file from elsewhere: only what could have been made here. */
    fun sanitized(): FamilyKhatma? = copy(name=plain(name,60),shares=shares.map {Share(plain(it.name,40),it.juz)},
        mine=mine?.takeIf {it in shares.indices},read=read.filterTo(mutableSetOf()) {it in 1..MUSHAF_PAGES}).takeIf {it.isValid}

    /** K1|id|name|end|finished juz|name=1,2~name=3,4 : nobody's pages, only names and juz. */
    val code: String get() {
        val people=shares.joinToString("~") {plain(it.name,40)+"="+it.juz.joinToString(",")}
        val raw=listOf("K1",id,plain(name,60),end?.toString() ?: "",done.sorted().joinToString(","),people).joinToString("|")
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.toByteArray(StandardCharsets.UTF_8))
    }
    val link get() = PREFIX+code

    companion object {
        const val PREFIX="najwa://khatma#"
        fun newId() = UUID.randomUUID().toString().filter {it!='-'}.take(12)
        /** The juz in order, as evenly as thirty divide. */
        fun split(names: List<String>): List<Share> {
            val n=names.size.coerceIn(1,30)
            var next=1
            return names.take(n).mapIndexed {i,name->
                val size=30/n+if(i<30%n) 1 else 0
                Share(name,(next until next+size).toList()).also {next+=size}
            }
        }
        /** A name without hidden characters or the marks this format uses. */
        fun plain(s: String, limit: Int) = cleanName(s.take(limit*4).map {if(it in "|~=#") ' ' else it}.joinToString(""),limit)
        /** Finds the link inside a whole message, or takes the bare code. */
        fun decode(text: String): FamilyKhatma? = runCatching {
            if(text.length>40_000) return null
            val code=text.trim().substringAfter("khatma#").takeWhile {it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it=='-' || it=='_'}
            val f=String(Base64.getUrlDecoder().decode(code),StandardCharsets.UTF_8).split('|')
            if(f.size!=6 || f[0]!="K1") return null
            val shares=f[5].split('~').filter {it.isNotEmpty()}.map {part->
                Share(plain(part.substringBefore('='),40),part.substringAfter('=',"").split(',').mapNotNull {it.toIntOrNull()})
            }
            FamilyKhatma(f[1],plain(f[2],60),shares,f[3].takeIf {it.isNotEmpty()}?.let {LocalDate.parse(it)},
                f[4].split(',').mapNotNull {it.toIntOrNull()}.toSet()).takeIf {it.isValid}
        }.getOrNull()
    }
}
