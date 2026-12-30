package org.najwa.app.ui

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Context
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityManager
import androidx.compose.runtime.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.najwa.app.platform.*
import org.najwa.core.*
import java.time.LocalDate

/** What stands on the page after a set of questions. */
sealed interface QuizEnd {
    val result: QuizResult
    /** A test, with its grade and certificate. */
    data class Test(override val result: QuizResult): QuizEnd
    /** What was missed, gone over again. */
    data class Review(override val result: QuizResult): QuizEnd
    data class Family(val players: List<String>,override val result: QuizResult): QuizEnd
    /** Questions about a surah, or the pages being memorised (null). */
    data class OfMushaf(override val result: QuizResult,val surah: Int?): QuizEnd
    /** Questions about a lesson, or a child's own (null). */
    data class Learnt(override val result: QuizResult,val lesson: String?): QuizEnd
    /** A lesson a parent made. */
    data class Own(override val result: QuizResult,val lesson: String): QuizEnd
}

/** The challenge's state, one for its pages, the lessons and the home page. Used from the main thread alone. */
object QuizModel {
    var state by mutableStateOf(QuizState());private set
    var runs by mutableStateOf<Map<QuizRun.Kind,QuizRun>>(emptyMap());private set
    var bank by mutableStateOf<QuizBank?>(null);private set
    /** What was answered before is known. */
    var known by mutableStateOf(false);private set
    var preparing by mutableStateOf(false);private set
    /** When the time of the question on screen ends, on the phone's own clock since it was started; null without a limit. */
    var deadline by mutableStateOf<Long?>(null);private set
    /** The end that is on its page, the answers opened, and the practice just finished. */
    var end by mutableStateOf<QuizEnd?>(null)
    var answersOf by mutableStateOf<QuizResult?>(null)
    var practised by mutableStateOf<QuizResult?>(null)
    /** Surahs with enough to ask about; empty until worked out, so nothing is offered too early. */
    var surahs by mutableStateOf<Set<Int>>(emptySet());private set
    /** The pages being memorised hold enough verses to go on from. */
    var hifz by mutableStateOf(false);private set
    /** The verse in front of the person when they asked for questions about its surah. */
    var from: Int?=null
    private var weighed: Set<Int>?=null
    /** The question on screen, being thought about since then. */
    private var open: Pair<QuizRun.Kind,Long>?=null
    private var today: Pair<LocalDate,QuizQuestion?>?=null
    private val later=Later(QuizStore::save)
    private val laterRuns=Later(QuizStore::saveRuns)

    // ── What is kept ──
    suspend fun know(context: Context) {
        if(known)return
        val (s,r)=withContext(Dispatchers.IO) {QuizStore.load(context) to QuizStore.runs(context)}
        if(!known) {state=s;runs=r;known=true}
    }
    /** The questions are read once, away from the page. */
    suspend fun load(context: Context) {
        know(context)
        if(bank!=null)return
        val b=withContext(Dispatchers.IO) {runCatching {QuizStore.bank(context)}.onFailure {Log.e("Najwa","questions",it)}.getOrNull()}
        if(bank==null && b!=null) {bank=b;today=null;renew(context)}
    }
    /** A question corrected or taken out by an update is not kept as it was among what was missed. */
    private fun renew(context: Context) {bank?.let {b->change(context) {s->s.missed.mapNotNull(b::current).let {if(it==s.missed) s else s.copy(missed=it)}}}}
    fun change(context: Context,f: (QuizState)->QuizState) {
        if(!known)return
        val n=f(state)
        if(n==state)return
        val answered=n.daily!=state.daily
        state=n;later.save(context,n)
        // Answered, wherever it was opened from: its alert goes at once.
        if(answered)QuizReminder.answered(context)
    }
    private fun set(context: Context,r: Map<QuizRun.Kind,QuizRun>) {if(r!=runs) {runs=r;laterRuns.save(context,r)}}
    /** A backup brought back, or the results erased (an empty state): nothing of before stays on the way. */
    fun restore(context: Context,s: QuizState) {
        open=null;deadline=null;end=null;answersOf=null;practised=null;known=true
        set(context,emptyMap());state=s.sanitized();later.save(context,state);renew(context)
    }
    /** After a backup wrote the file itself. */
    suspend fun reread(context: Context) {val s=withContext(Dispatchers.IO) {QuizStore.load(context)};restore(context,s)}

    // ── Beginning ──
    private fun rng()=SeededRandom(System.nanoTime().toULong() xor 0x5DEECE66DuL)
    /** How many questions the chosen subjects hold; null when the mushaf gives as many as wanted. */
    fun available(level: QuizLevel,mushaf: Boolean): Int? =if(mushaf && QuizTopic.QURAN in state.topics) null else bank?.questions?.count {it.level==level && it.topic in state.topics}
    /** Picks away from the page, since the mushaf is searched for its questions. False when there is nothing to ask. */
    private suspend fun ready(context: Context,kind: QuizRun.Kind,pick: (QuizBank,QuranText?)->QuizRun?): Boolean {
        if(preparing)return false
        preparing=true
        try {
            load(context)
            val b=bank ?: QuizBank(emptyList())
            val run=withContext(Dispatchers.Default) {val m=runCatching {Mushaf.load(context).words}.getOrNull();pick(b,m)}
            if(run==null || !run.isValid)return false
            end(context,kind);set(context,runs+(kind to run))
            return true
        } finally {preparing=false}
    }
    /** What was answered in one left on the way counts already. */
    private fun counted(kind: QuizRun.Kind)=runs[kind]?.answers.orEmpty().fold(state) {s,a->s.note(a)}
    suspend fun begin(context: Context,level: QuizLevel): Boolean {
        know(context);val s=counted(QuizRun.Kind.TEST);val held=AyahMarks.memo(context).keys
        return ready(context,QuizRun.Kind.TEST) {b,m->
            // Surahs being memorised come up a little more often.
            b.pick(s,level,m,rng(),favour=m?.let {MushafQuiz.surahsOn(held,it)}.orEmpty()).takeIf {it.isNotEmpty()}?.let {QuizRun(QuizRun.Kind.TEST,level,it,s.seconds,topics=s.topics.sortedBy {t->t.ordinal})}
        }
    }
    /** Ten questions of one subject, without time or grade: what was missed in it first, then what is new. */
    suspend fun practise(context: Context,topic: QuizTopic,level: QuizLevel): Boolean {
        know(context);val s=counted(QuizRun.Kind.PRACTICE).copy(topics=setOf(topic),count=10)
        return ready(context,QuizRun.Kind.PRACTICE) {b,m->QuizRun(QuizRun.Kind.PRACTICE,level,b.pick(s,level,m,rng(),again=5))}
    }
    /** The same number of questions for each person, in turn; an empty name is shown by its place. */
    suspend fun play(context: Context,family: QuizFamily): Boolean {
        know(context);val f=family.sanitized();change(context) {it.copy(family=f)}
        val s=state.saw(runs[QuizRun.Kind.FAMILY]?.answers.orEmpty().map {it.question.id})
        return ready(context,QuizRun.Kind.FAMILY) {b,m->QuizRun(QuizRun.Kind.FAMILY,f.level,b.family(s,f.names.size,f.each,f.level,m,rng()),players=f.names)}
    }
    /** What was missed, asked again in another order, without a grade. */
    fun review(context: Context): Boolean {
        val r=rng();val list=state.missed.map {it to r.next()}.sortedBy {it.second}.take(20).map {it.first.mixed(r)}
        if(list.isEmpty())return false
        end(context,QuizRun.Kind.REVIEW);set(context,runs+(QuizRun.Kind.REVIEW to QuizRun(QuizRun.Kind.REVIEW,list.first().level,list)))
        return true
    }
    /** Questions about a surah in front of the person, or (null) which verse comes next in the pages being memorised; without a grade. */
    suspend fun ask(context: Context,surah: Int?,verse: Int?=null): Boolean {
        know(context);from=verse;val seen=state.seen;val held=AyahMarks.memo(context).keys
        return ready(context,QuizRun.Kind.MUSHAF) {b,m->
            (if(m==null) emptyList() else if(surah!=null) MushafQuiz.ask(surah,b,m,seen,rng()) else MushafQuiz.ask(held,m,seen,rng()))
                .takeIf {it.isNotEmpty()}?.let {QuizRun(QuizRun.Kind.MUSHAF,it.first().level,it,surah=surah)}
        }
    }
    /** Questions about a lesson just read, without a grade; null for a child's own. */
    suspend fun learn(context: Context,lesson: String?): Boolean {
        know(context);val kind=if(lesson==null) QuizRun.Kind.CHILDREN else QuizRun.Kind.LESSON;val s=counted(kind)
        return ready(context,kind) {b,_->
            (if(lesson!=null) b.ask(lesson,s,rng()) else b.forChildren(s,rng())).takeIf {it.isNotEmpty()}?.let {QuizRun(kind,it.first().level,it,lesson=lesson)}
        }
    }
    /** A parent's own lesson, its questions and their answers in another order each time. */
    suspend fun own(context: Context,lesson: String): Boolean {
        know(context);val l=withContext(Dispatchers.IO) {KidsStore.find(context,lesson)} ?: return false;val r=rng()
        val list=l.ready.map {it.asQuestion() to r.next()}.sortedBy {it.second}.take(KidsStore.SITTING).map {it.first.mixed(r)}
        val run=QuizRun(QuizRun.Kind.OWN,QuizLevel.EASY,list,lesson=lesson);if(list.isEmpty() || !run.isValid)return false
        end(context,QuizRun.Kind.OWN);set(context,runs+(QuizRun.Kind.OWN to run));return true
    }
    /** The same question for everyone that day. */
    fun question(day: LocalDate): QuizQuestion? {
        val b=bank ?: return null
        today?.let {if(it.first==day)return it.second}
        return b.daily(day).also {today=day to it}
    }
    /** The question of the day still waits, and is known. */
    fun dailyWaits(day: LocalDate)=known && day !in state.daily && question(day)!=null
    fun openDaily(day: LocalDate): Boolean {
        if(!dailyWaits(day))return false
        val q=question(day) ?: return false
        runs=runs+(QuizRun.Kind.DAILY to QuizRun(QuizRun.Kind.DAILY,q.level,listOf(q),day=day.toString()))
        return true
    }
    /** Which surahs and which memorised pages have enough to ask about, worked out away from the page. */
    suspend fun weigh(context: Context) {
        load(context);val b=bank ?: return;val pages=AyahMarks.memo(context).keys.toSet()
        if(surahs.isNotEmpty() && weighed==pages)return
        val first=surahs.isEmpty()
        val (s,h)=withContext(Dispatchers.Default) {val m=runCatching {Mushaf.load(context).words}.getOrNull();(if(m!=null && first) MushafQuiz.surahs(b,m) else null) to (m!=null && MushafQuiz.enough(pages,m))}
        s?.let {surahs=it};hifz=h;weighed=pages
    }

    // ── Answering ──
    /** The question is in front of the person: its time runs, if one was asked for. */
    fun resume(context: Context,kind: QuizRun.Kind,limited: Boolean) {
        open?.let {if(it.first==kind)return;pause(context,it.first)}
        val r=runs[kind] ?: return
        if(r.answer!=null)return
        val now=SystemClock.elapsedRealtime();open=kind to now
        deadline=if(limited && r.seconds>0) now+((r.left ?: r.seconds.toDouble())*1000).toLong() else null
    }
    /** Out of sight, no time runs. */
    fun pause(context: Context,kind: QuizRun.Kind) {
        val o=open?.takeIf {it.first==kind} ?: return
        val now=SystemClock.elapsedRealtime();val left=deadline?.let {maxOf((it-now)/1000.0,1.0)}
        open=null;deadline=null
        val r=runs[kind]?.takeIf {it.answer==null} ?: return
        set(context,runs+(kind to r.copy(spent=r.spent+((now-o.second)/1000.0).coerceIn(0.0,3600.0),left=if(left!=null) minOf(left,r.seconds.toDouble()) else r.left)))
    }
    /** The choice, or null when the time ran out. */
    fun answer(context: Context,kind: QuizRun.Kind,chosen: Int?) {
        pause(context,kind)
        val r=runs[kind]?.takeIf {it.answer==null} ?: return
        val a=QuizAnswer(r.question,chosen);set(context,runs+(kind to r.copy(answers=r.answers+a,left=null)))
        if(kind==QuizRun.Kind.DAILY)r.day?.let {d->change(context) {it.copy(daily=it.daily+(LocalDate.parse(d) to a.right)).note(a)}}
    }
    /** The next question (null), or the page that comes after the last one. */
    fun next(context: Context,kind: QuizRun.Kind): Screen? {
        val r=runs[kind]?.takeIf {it.answer!=null} ?: return null
        if(!r.isLast) {set(context,runs+(kind to r.copy(at=r.at+1)));return null}
        val name=if(kind==QuizRun.Kind.TEST) state.name else ""
        val result=QuizResult(java.util.UUID.randomUUID().toString().uppercase(java.util.Locale.ROOT),System.currentTimeMillis(),r.level,name,r.answers,Math.round(r.spent).toInt(),state.look,r.topics)
        var to=Screen.QUIZ_END
        when(kind) {
            QuizRun.Kind.DAILY -> to=Screen.QUIZ
            QuizRun.Kind.TEST -> {change(context) {it.record(result)};end=QuizEnd.Test(result)}
            QuizRun.Kind.FAMILY -> {change(context) {it.saw(r.questions.map(QuizQuestion::id))};end=QuizEnd.Family(r.players.orEmpty(),result)}
            QuizRun.Kind.OWN -> {end=QuizEnd.Own(result,r.lesson.orEmpty());KidsStore.lit(context,r.lesson.orEmpty(),starsOf(result))}
            else -> {
                note(context,r.answers)
                when(kind) {
                    QuizRun.Kind.PRACTICE -> {practised=result;to=Screen.QUIZ_TOPIC}
                    QuizRun.Kind.MUSHAF -> end=QuizEnd.OfMushaf(result,r.surah)
                    QuizRun.Kind.LESSON,QuizRun.Kind.CHILDREN -> end=QuizEnd.Learnt(result,r.lesson)
                    else -> end=QuizEnd.Review(result)
                }
            }
        }
        set(context,runs-kind)
        return to
    }
    /** Left for good: what was answered is still remembered, so it is not asked again soon and what was missed can be gone over. */
    fun end(context: Context,kind: QuizRun.Kind) {
        if(open?.first==kind) {open=null;deadline=null}
        val r=runs[kind] ?: return
        if(kind==QuizRun.Kind.FAMILY)change(context) {it.saw(r.answers.map {a->a.question.id})} else if(kind!=QuizRun.Kind.DAILY && kind!=QuizRun.Kind.OWN)note(context,r.answers)
        set(context,runs-kind)
    }
    private fun note(context: Context,answers: List<QuizAnswer>) {if(answers.isNotEmpty())change(context) {s->answers.fold(s) {n,a->n.note(a)}.sanitized()}}

    // ── Certificates ──
    /** The name for this certificate. The one written on the latest test is kept for the next ones; an older one renamed changes itself alone. */
    fun sign(context: Context,id: String,name: String) {
        val clean=name.trim().takeCodePoints60()
        change(context) {s->
            if(s.results.any {it.id==id}) (if(s.results.last().id==id) s.copy(name=clean) else s).sign(id,clean,System.currentTimeMillis())
            else s.copy(completions=s.completions.map {if(it.id==id) it.copy(name=clean) else it})
        }
    }
    /** The template of this certificate, and the one the next begin with. */
    fun dress(context: Context,id: String,look: QuizLook)=change(context) {s->
        s.copy(look=look.id,results=s.results.map {if(it.id==id) it.copy(look=look.id) else it},completions=s.completions.map {if(it.id==id) it.copy(look=look.id) else it})
    }
    fun paper(id: String): QuizPaper? =state.completions.firstOrNull {it.id==id}?.let {QuizPaper.All(it)} ?: state.results.firstOrNull {it.id==id}?.let {QuizPaper.Test(it)}
    /** For whoever had passed all four levels before Najwa gave a certificate for them. */
    fun settle(context: Context)=change(context) {it.withCompletions(System.currentTimeMillis())}
    /** Another certificate for all four levels, with what was reached since. */
    fun issueBetter(context: Context,c: QuizCompletion): String? {
        val n=state.better(c,System.currentTimeMillis()) ?: return null
        change(context) {it.copy(completions=(it.completions+n).takeLast(12))}
        return n.id
    }
}
internal fun String.takeCodePoints60()=if(codePointCount(0,length)<=60) this else substring(0,offsetByCodePoints(0,60))

/** Nobody who listens, or moves by switches or by voice, is hurried. */
internal fun unhurried(context: Context): Boolean {
    val m=context.getSystemService(AccessibilityManager::class.java) ?: return false
    if(!m.isEnabled)return false
    return m.isTouchExplorationEnabled || runCatching {m.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)}.getOrDefault(emptyList()).any {s->
        s.feedbackType and (AccessibilityServiceInfo.FEEDBACK_SPOKEN or AccessibilityServiceInfo.FEEDBACK_BRAILLE)!=0 || s.id.orEmpty().lowercase().let {"switchaccess" in it || "voiceaccess" in it}
    }
}

/** What a certificate is drawn from: a test, or all four levels. */
sealed interface QuizPaper {
    val id: String;val name: String;val look: QuizLook;val date: Long;val passed: Boolean;val percent: Int;val serial: String
    fun named(name: String): QuizPaper
    data class Test(val r: QuizResult): QuizPaper {
        override val id get()=r.id;override val name get()=r.name;override val look get()=QuizLook.of(r.look);override val date get()=r.date;override val passed get()=r.passed;override val percent get()=r.percent;override val serial get()=r.serial
        override fun named(name: String)=Test(r.copy(name=name))
    }
    data class All(val c: QuizCompletion): QuizPaper {
        override val id get()=c.id;override val name get()=c.name;override val look get()=QuizLook.of(c.look);override val date get()=c.date;override val passed get()=true;override val percent get()=c.percent;override val serial get()=c.serial
        override fun named(name: String)=All(c.copy(name=name))
    }
}
