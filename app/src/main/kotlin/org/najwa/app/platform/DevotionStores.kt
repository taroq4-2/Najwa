package org.najwa.app.platform

import android.content.Context
import org.najwa.app.ui.Adhkar
import org.najwa.core.AdhkarBook
import org.najwa.core.DhikrCategory
import org.najwa.core.DhikrPlace
import org.najwa.core.KhatmaRule
import org.najwa.core.Prayer
import org.najwa.core.dhikrKey
import java.time.LocalDate

/** Day-by-day counts kept as "2026-11-24=240;2026-11-23=99" (a few weeks only). */
internal object DayCounts {
    fun parse(raw: String?): Map<LocalDate,Int> = raw.orEmpty().split(';').mapNotNull {
        val (d,n)=it.split('=').takeIf {p->p.size==2} ?: return@mapNotNull null
        runCatching {LocalDate.parse(d) to n.toInt().coerceIn(0,1_000_000)}.getOrNull()
    }.toMap()
    fun format(days: Map<LocalDate,Int>,today: LocalDate,keep: Long=60) =
        days.filterKeys {!it.isBefore(today.minusDays(keep))}.entries.sortedByDescending {it.key}.joinToString(";") {"${it.key}=${it.value}"}
    /** Consecutive days with activity, ending today (or yesterday when today has none yet). */
    fun streak(active: Set<LocalDate>,today: LocalDate): Int {
        var day=if(today in active) today else today.minusDays(1)
        var n=0
        while(day in active) {n++;day=day.minusDays(1)}
        return n
    }
}

/** The tasbeeh counter, shared by the app screen and the home-screen widget. */
object TasbeehStore {
    /** After-prayer tasbeeh: SubhanAllah 33, Alhamdulillah 33, Allahu akbar 34 (Muslim). Indices into the phrase list. */
    val sequence=listOf(0 to 33,1 to 33,2 to 34)

    data class State(val phrase: Int=0,val target: Int=33,val count: Int=0,val total: Int=0,val rounds: Int=0,
                     val sequenceMode: Boolean=false,val step: Int=0,val haptics: Boolean=true,val volumeKeys: Boolean=false,val keepAwake: Boolean=false,
                     /** Other words than the seven phrases, chosen from a dhikr's page. */ val words: String="") {
        val currentPhrase get()=if(sequenceMode) sequence[step].first else phrase
        val currentTarget get()=if(sequenceMode) sequence[step].second else target
        /** The words being counted. */
        val currentWords get()=if(!sequenceMode && words.isNotEmpty()) words else Adhkar.tasbeeh.getOrElse(currentPhrase) {Adhkar.tasbeeh[0]}
        /** Whether the tasbeeh is on these words already: its count then goes on. */
        fun counts(text: String)=!sequenceMode && dhikrKey(currentWords)==dhikrKey(text)
        /** Begins these words from nothing, unless it is on them already. */
        fun on(text: String): State {
            if(counts(text))return this
            val w=AdhkarBook.tasbeehWords(text) ?: return this
            val i=Adhkar.tasbeeh.indexOf(w)
            return copy(phrase=if(i>=0) i else phrase,words=if(i>=0) "" else w,sequenceMode=false,step=0,count=0)
        }
    }
    /** What a tap finished: nothing, one round of the target, or the whole after-prayer sequence. */
    enum class Outcome {COUNTED,ROUND,SEQUENCE}

    private fun prefs(context: Context)=context.getSharedPreferences("tasbeeh",Context.MODE_PRIVATE)

    fun read(context: Context): State = prefs(context).let {s->
        State(s.getInt("phrase",0).coerceAtLeast(0),s.getInt("target",33).coerceAtLeast(0),s.getInt("count",0).coerceAtLeast(0),
            s.getInt("total",0).coerceAtLeast(0),s.getInt("rounds",0),s.getBoolean("sequence",false),s.getInt("step",0).coerceIn(0,sequence.lastIndex),
            s.getBoolean("haptics",true),s.getBoolean("volumeKeys",false),s.getBoolean("keepAwake",false),s.getString("words","").orEmpty())
    }
    fun write(context: Context,s: State) {
        prefs(context).edit().putInt("phrase",s.phrase).putInt("target",s.target).putInt("count",s.count).putInt("total",s.total)
            .putInt("rounds",s.rounds).putBoolean("sequence",s.sequenceMode).putInt("step",s.step).putBoolean("haptics",s.haptics)
            .putBoolean("volumeKeys",s.volumeKeys).putBoolean("keepAwake",s.keepAwake).putString("words",s.words).apply()
    }

    /** A new phrase, target or a fresh start: the round finished before it can no longer be taken back. */
    fun choose(context: Context,s: State) {write(context,s);keepRound(context,null)}
    /** Puts these words on the tasbeeh; one that counts them already goes on where it was. */
    fun start(context: Context,words: String) {val s=read(context);if(!s.counts(words))choose(context,s.on(words))}

    /** The last finished round: what it was, the record it made, and the after-prayer adhkar it completed. */
    private data class Round(val target: Int,val step: Int,val rounds: Int,val record: String,val after: List<Int>,val day: String="")
    private fun lastRound(context: Context): Round? = prefs(context).getString("last",null)?.split('|')?.takeIf {it.size in 5..6}?.let {f->
        val n=f.take(3).map {it.toIntOrNull() ?: return null}
        Round(n[0].coerceIn(1,10_000),n[1].coerceIn(0,sequence.lastIndex),n[2].coerceAtLeast(0),f[3],f[4].split(',').mapNotNull {it.toIntOrNull()},f.getOrElse(5) {""})
    }
    private fun keepRound(context: Context,r: Round?)=prefs(context).edit().apply {
        if(r==null)remove("last") else putString("last",listOf(r.target,r.step,r.rounds,r.record,r.after.joinToString(","),r.day).joinToString("|"))
    }.apply()

    /** [after]: the prayer this tasbeeh follows, when its adhkar are still open. */
    @Synchronized fun tap(context: Context,today: LocalDate=WorshipDay.today(context),after: Prayer?=null): Pair<State,Outcome> {
        val s=read(context)
        val count=s.count+1
        val target=s.currentTarget
        val (next,outcome)=when {
            target<=0 || count<target -> s.copy(count=count) to Outcome.COUNTED
            s.sequenceMode && s.step<sequence.lastIndex -> s.copy(count=0,step=s.step+1) to Outcome.ROUND
            s.sequenceMode -> s.copy(count=0,step=0,rounds=s.rounds+1) to Outcome.SEQUENCE
            else -> s.copy(count=0,rounds=s.rounds+1) to Outcome.ROUND
        }
        val result=next.copy(total=s.total+1)
        write(context,result)
        addToday(context,today,1)
        // A completed round of a phrase with linked evidence becomes one worship record (the sequence is not mapped).
        val record=if(outcome==Outcome.ROUND && !s.sequenceMode && WorshipSettingsStore.read(context).enabled)
            WorshipRecorder.onTasbeehRound(context,s.phrase,target,today,s.words) else null
        // The same tasbeeh is part of the adhkar after the prayer: said once, it is not asked for again.
        val done=if(outcome==Outcome.SEQUENCE && after!=null) AdhkarProgressStore.completeThirtyThrees(context,after,today) else emptyList()
        keepRound(context,if(outcome==Outcome.COUNTED) null else Round(target,s.step,s.rounds,record.orEmpty(),done,today.toString()))
        return result to outcome
    }
    /** Takes back the last tap (an accidental double tap); the tap that finished a round takes the round and its record with it. */
    @Synchronized fun undo(context: Context,today: LocalDate=WorshipDay.today(context)): State {
        val s=read(context)
        // A round finished on another day keeps its record there: it is not taken back.
        val last=lastRound(context)?.takeIf {it.day.isEmpty() || it.day==today.toString()}
        if(s.count==0 && last==null)return s
        val result=(if(s.count==0 && last!=null) s.copy(count=last.target-1,step=last.step,rounds=last.rounds) else s.copy(count=s.count-1))
            .copy(total=(s.total-1).coerceAtLeast(0))
        if(s.count==0 && last!=null) {
            if(last.record.isNotEmpty())WorshipStore.remove(context,today,last.record)
            if(last.after.isNotEmpty())AdhkarProgressStore.reopenThirtyThrees(context,last.after,today)
            keepRound(context,null)
        }
        write(context,result)
        addToday(context,today,-1)
        return result
    }

    /** One said outside the tasbeeh itself, in the widget of the changing adhkar: part of the day's tasbeeh all the same. */
    @Synchronized fun addOne(context: Context,today: LocalDate) {val s=read(context);write(context,s.copy(total=s.total+1));addToday(context,today,1)}
    private fun addToday(context: Context,today: LocalDate,delta: Int) {
        val days=DayCounts.parse(prefs(context).getString("days",null)).toMutableMap()
        days[today]=((days[today] ?: 0)+delta).coerceAtLeast(0)
        prefs(context).edit().putString("days",DayCounts.format(days,today)).apply()
    }
    fun today(context: Context,today: LocalDate=WorshipDay.today(context))=DayCounts.parse(prefs(context).getString("days",null))[today] ?: 0
    fun week(context: Context,today: LocalDate=WorshipDay.today(context))=
        DayCounts.parse(prefs(context).getString("days",null)).filterKeys {!it.isBefore(today.minusDays(6)) && !it.isAfter(today)}.values.sum()
}

/** Today's adhkar progress per category, and the days each category was completed. */
object AdhkarProgressStore {
    private fun prefs(context: Context)=context.getSharedPreferences("adhkar",Context.MODE_PRIVATE)

    /** Remaining counts for today, or null when this category has not been started today. */
    fun remaining(context: Context,category: String,size: Int,today: LocalDate=WorshipDay.today(context)): List<Int>? {
        val raw=prefs(context).getString("p_$category",null) ?: return null
        val (date,values)=raw.split('|').takeIf {it.size==2} ?: return null
        if(date!=today.toString())return null
        return values.split(',').mapNotNull {it.toIntOrNull()}.takeIf {it.size==size}
    }
    /** Said once with each prayer. */
    private val OF_A_PRAYER=setOf("after",DhikrCategory.MOSQUE.key,DhikrCategory.ADHAN.key)
    private fun ofPrayer(context: Context,c: DhikrCategory)=if(c.key in OF_A_PRAYER) WorshipDay.currentPrayer(context) else null
    /** What belongs to today's set: the prayer it follows, items finished in sets before it, and whether the day was complete before it. */
    private data class Meta(val prayer: Prayer?=null,val carried: Int=0,val doneBefore: Boolean=false)
    private fun meta(context: Context,category: String,today: LocalDate): Meta {
        val f=prefs(context).getString("m_$category",null).orEmpty().split('|')
        if(f.size!=4 || f[0]!=today.toString())return Meta()
        return Meta(Prayer.entries.firstOrNull {it.name==f[1]},(f[2].toIntOrNull() ?: 0).coerceIn(0,100_000),f[3]=="1")
    }
    private fun keepMeta(context: Context,category: String,m: Meta,today: LocalDate)=
        prefs(context).edit().putString("m_$category","$today|${m.prayer?.name.orEmpty()}|${m.carried}|${if(m.doneBefore)1 else 0}").apply()

    fun saveRemaining(context: Context,category: String,remaining: List<Int>,today: LocalDate=WorshipDay.today(context),
                      current: Prayer?=if(category in OF_A_PRAYER) WorshipDay.currentPrayer(context) else null) {
        prefs(context).edit().putString("p_$category","$today|${remaining.joinToString(",")}").apply()
        var m=meta(context,category,today)
        if(category in OF_A_PRAYER && m.prayer==null && current!=null) {m=m.copy(prayer=current);keepMeta(context,category,m,today)}
        // After-prayer adhkar belong to the prayer whose time was running when they began.
        val of=if(category=="after") m.prayer ?: current else null
        if(remaining.all {it==0}) {
            setDone(context,category,today,true)
            if(of!=null)AfterPrayerMarks.mark(context,today,of)
        } else {
            if(!m.doneBefore)setDone(context,category,today,false)
            if(of!=null)AfterPrayerMarks.unmark(context,today,of)
        }
    }
    /** A new set: what the one before finished still counts for the day, and the new one belongs to no prayer yet. */
    fun restart(context: Context,category: String,counts: List<Int>,today: LocalDate=WorshipDay.today(context)) {
        val m=meta(context,category,today)
        val before=remaining(context,category,counts.size,today)?.count {it==0} ?: 0
        keepMeta(context,category,Meta(null,m.carried+before,today in doneDays(context,category)),today)
        WorshipRecorder.onAdhkarRestart(context,category,today)
        prefs(context).edit().putString("p_$category","$today|${counts.joinToString(",")}").apply()
    }
    /** Items completed today, in this set and those before it. */
    fun doneItems(context: Context,category: String,size: Int,today: LocalDate=WorshipDay.today(context))=
        (remaining(context,category,size,today)?.count {it==0} ?: 0)+meta(context,category,today).carried
    /** What was counted after another prayer does not count for this one. */
    fun afterIsForAnother(context: Context,prayer: Prayer,today: LocalDate=WorshipDay.today(context))=
        remaining(context,"after",Adhkar.afterPrayer.size,today)!=null && meta(context,"after",today).prayer?.let {it!=prayer}==true
    fun afterLeft(context: Context,prayer: Prayer,today: LocalDate=WorshipDay.today(context)): Int {
        val size=Adhkar.afterPrayer.size
        val left=remaining(context,"after",size,today)?.count {it>0} ?: size
        return if(left==0 || afterIsForAnother(context,prayer,today)) size else left
    }
    private val afterCounts get()=Adhkar.afterPrayer.map {it.count}
    private fun saveAfter(context: Context,values: List<Int>,today: LocalDate,current: Prayer?) {
        saveRemaining(context,"after",values,today,current)
        if(WorshipSettingsStore.read(context).enabled)WorshipRecorder.onAdhkar(context,"after",Adhkar.afterPrayer,values,today)
    }
    internal fun completeThirtyThrees(context: Context,prayer: Prayer,today: LocalDate): List<Int> {
        if(afterIsForAnother(context,prayer,today))restart(context,"after",afterCounts,today)
        val now=remaining(context,"after",afterCounts.size,today) ?: afterCounts
        val same=now.indices.filter {Adhkar.afterPrayer[it].count==33 && now[it]>0}
        if(same.isNotEmpty())saveAfter(context,now.mapIndexed {i,n->if(i in same) 0 else n},today,prayer)
        return same
    }
    internal fun reopenThirtyThrees(context: Context,items: List<Int>,today: LocalDate) {
        val now=remaining(context,"after",afterCounts.size,today) ?: return
        saveAfter(context,now.mapIndexed {i,n->if(i in items && n==0) afterCounts[i] else n},today,null)
    }
    private fun setDone(context: Context,category: String,today: LocalDate,done: Boolean) {
        val days=doneDays(context,category)
        val next=if(done) days+today else days-today
        if(next!=days)prefs(context).edit().putString("done_$category",next.filter {!it.isBefore(today.minusDays(400))}.sorted().joinToString(",")).apply()
    }
    fun doneDays(context: Context,category: String): Set<LocalDate> =
        prefs(context).getString("done_$category",null).orEmpty().split(',').mapNotNull {runCatching {LocalDate.parse(it)}.getOrNull()}.toSet()
    fun streak(context: Context,category: String,today: LocalDate=WorshipDay.today(context))=DayCounts.streak(doneDays(context,category),today)

    /** Whether the category opens afresh: the adhkar after a prayer belong to that prayer, and those of the mosque, the adhan and ruqyah to each time. */
    fun beginsAgain(context: Context,category: DhikrCategory,prayer: Prayer?=ofPrayer(context,category),today: LocalDate=WorshipDay.today(context)): Boolean {
        val complete=remaining(context,category.key,Adhkar.items(category).size,today)?.all {it==0}==true
        return when(category) {
            DhikrCategory.RUQYAH -> complete
            // Begun at one prayer and left, they begin afresh at the next.
            DhikrCategory.MOSQUE,DhikrCategory.ADHAN -> complete || prayer!=null && meta(context,category.key,today).prayer?.let {it!=prayer}==true
            DhikrCategory.AFTER -> prayer!=null && (complete || afterIsForAnother(context,prayer,today)) && !AfterPrayerMarks.done(context,today,prayer)
            else -> false
        }
    }
    /** How many times a dhikr is still to be said in its page today. */
    fun left(context: Context,place: DhikrPlace,today: LocalDate=WorshipDay.today(context),prayer: Prayer?=ofPrayer(context,place.category)): Int {
        val items=Adhkar.items(place.category);val whole=items.getOrNull(place.index)?.count ?: return 0
        if(beginsAgain(context,place.category,prayer,today))return whole
        return (remaining(context,place.category.key,items.size,today)?.getOrNull(place.index) ?: whole).coerceIn(0,whole)
    }
    /** One more said of a dhikr in its page's own count, from outside the page. Returns what is left of it. */
    @Synchronized fun say(context: Context,place: DhikrPlace,today: LocalDate=WorshipDay.today(context),prayer: Prayer?=null): Int {
        val key=place.category.key;val items=Adhkar.items(place.category);val counts=items.map {it.count}
        if(beginsAgain(context,place.category,prayer,today))restart(context,key,counts,today)
        val next=(remaining(context,key,items.size,today) ?: counts).toMutableList()
        if(next[place.index]<=0)return 0
        next[place.index]--
        saveRemaining(context,key,next,today,prayer?.takeIf {key in OF_A_PRAYER} ?: ofPrayer(context,place.category))
        if(next[place.index]==0 && WorshipSettingsStore.read(context).enabled)WorshipRecorder.onAdhkar(context,key,items,next,today)
        return next[place.index]
    }
}

/** Quran reading: where you reached in the 604-page Madinah mushaf, a daily goal and completed khatmas. */
object QuranStore {
    const val PAGES=604
    /** Highest daily goal: a khatma in a week needs 87 pages a day. */
    const val MAX_GOAL=120
    data class State(val page: Int=0,val goal: Int=4,val khatmas: Int=0)

    private fun prefs(context: Context)=context.getSharedPreferences("quran",Context.MODE_PRIVATE)
    /** The state with today's goal: with a dated plan, the pages needed to finish on time (it grows if you fall behind). */
    fun read(context: Context)=prefs(context).let {
        val page=it.getInt("page",0).coerceIn(0,PAGES)
        State(page,adaptiveGoal(context,page) ?: it.getInt("goal",4).coerceIn(1,MAX_GOAL),it.getInt("khatmas",0).coerceAtLeast(0))
    }
    private fun write(context: Context,s: State)=prefs(context).edit().putInt("page",s.page).putInt("goal",s.goal).putInt("khatmas",s.khatmas).apply()
    /** A fixed number of pages a day (ends a dated plan). */
    fun setGoal(context: Context,goal: Int) {
        prefs(context).edit().remove("planEnd").remove("planDays").remove("undoPlanEnd").remove("undoPlanDays").apply()
        write(context,read(context).copy(goal=goal.coerceIn(1,MAX_GOAL)))
    }
    /** A khatma in [days] days from today, from where you are now; the daily portion adapts to stay on time. */
    fun setPlan(context: Context,days: Int,today: LocalDate=WorshipDay.today(context)) {
        val d=days.coerceIn(1,365)
        val end=today.plusDays(d-1L).toString()
        // Taking back a page read before never takes the plan with it.
        prefs(context).edit().putString("planEnd",end).putInt("planDays",d).putString("undoPlanEnd",end).putInt("undoPlanDays",d).apply()
        write(context,read(context))
    }
    fun planDays(context: Context)=planEnd(context)?.let {prefs(context).getInt("planDays",0)} ?: 0
    fun planEnd(context: Context,today: LocalDate=WorshipDay.today(context))=
        prefs(context).getString("planEnd",null)?.let {runCatching {LocalDate.parse(it)}.getOrNull()}?.takeIf {!it.isBefore(today)}
    /** The plan's day went by and the khatma is still open. */
    fun planPassed(context: Context,today: LocalDate=WorshipDay.today(context))=planEnd(context,LocalDate.MIN)?.isBefore(today)==true
    /** Pages left at the start of today, shared over the days left until the plan's end. */
    private fun adaptiveGoal(context: Context,page: Int): Int? {
        val today=WorshipDay.today(context)
        val end=planEnd(context,today) ?: return null
        // Pages read apart from the khatma (a shared one, al-Kahf, a revision) do not make the portion larger.
        val start=dayStart(context,today) ?: (page-today(context,today))
        val left=(PAGES-start.coerceIn(0,PAGES)).coerceAtLeast(1)
        val days=(java.time.temporal.ChronoUnit.DAYS.between(today,end)+1).toInt().coerceAtLeast(1)
        return ((left+days-1)/days).coerceIn(1,MAX_GOAL)
    }
    /** The khatma's mark as [today] began, once something was read in it. */
    private fun dayStart(context: Context,today: LocalDate)=prefs(context).getString("dayStart",null)?.takeIf {it.startsWith("$today|")}?.substringAfter('|')?.toIntOrNull()
    private fun setDayStart(context: Context,today: LocalDate,page: Int)=prefs(context).edit().putString("dayStart","$today|${page.coerceIn(0,PAGES)}").apply()
    /** Completed khatmas, newest first: the day each ended and how many days it took (when its start is known). */
    fun khatmaLog(context: Context): List<Pair<LocalDate,Int?>> = prefs(context).getString("khatmaLog",null).orEmpty().split(';').mapNotNull {
        val parts=it.split('|');val d=runCatching {LocalDate.parse(parts[0])}.getOrNull() ?: return@mapNotNull null
        d to parts.getOrNull(1)?.toIntOrNull()
    }
    private fun khatmaCompleted(context: Context,today: LocalDate) {
        val start=prefs(context).getString("khatmaStart",null)?.let {runCatching {LocalDate.parse(it)}.getOrNull()}
        val days=start?.let {(java.time.temporal.ChronoUnit.DAYS.between(it,today)+1).toInt().coerceAtLeast(1)}
        val log=listOf("$today|${days ?: ""}")+prefs(context).getString("khatmaLog",null).orEmpty().split(';').filter {it.isNotBlank()}
        prefs(context).edit().putString("khatmaLog",log.take(100).joinToString(";"))
            .putLong("khatmaJustCompleted",System.currentTimeMillis()).remove("khatmaStart").remove("planEnd").remove("planDays").apply()
        // A plan made for the next khatma today counts from its beginning.
        setDayStart(context,today,0)
    }
    private fun noteStart(context: Context,today: LocalDate) {
        if(prefs(context).getString("khatmaStart",null)==null)prefs(context).edit().putString("khatmaStart",today.toString()).apply()
    }
    /** True once, right after a khatma was completed (the reader shows its moment then). */
    fun takeKhatmaMoment(context: Context): Boolean {
        val at=prefs(context).getLong("khatmaJustCompleted",0)
        if(at==0L || System.currentTimeMillis()-at>10*60_000L)return false
        prefs(context).edit().remove("khatmaJustCompleted").apply()
        return true
    }

    /** Records pages read today; passing the last page completes a khatma and starts again. */
    @Synchronized fun addPages(context: Context,pages: Int,today: LocalDate=WorshipDay.today(context)): State {
        if(pages<=0)return read(context)
        val s=read(context);val before=snapshot(context,s,today)
        noteStart(context,today)
        var page=s.page+pages
        var khatmas=s.khatmas
        if(page>=PAGES) {khatmas++;page-=PAGES;khatmaCompleted(context,today)}
        val result=s.copy(page=page.coerceIn(0,PAGES-1),khatmas=khatmas)
        // «Continue» goes on from here too, not from the page last opened.
        prefs(context).edit().remove("viewed").apply()
        write(context,result)
        addToday(context,today,pages)
        if(WorshipSettingsStore.read(context).enabled)remember(context,WorshipRecorder.onQuranRead(context,s.page+1,pages,today),before,khatmas>s.khatmas)
        return result
    }
    /**
     * One page confirmed in the mushaf reader. The khatma's mark moves only with pages in a row ([KhatmaRule]); any other
     * page (Al-Kahf on Friday, a revision) counts for the day alone. A khatma is complete at page 604 only when it was reached.
     */
    @Synchronized fun readPage(context: Context,page: Int,today: LocalDate=WorshipDay.today(context)): State {
        val s=read(context);val before=snapshot(context,s,today)
        val p=page.coerceIn(1,PAGES)
        val next=KhatmaRule.advances(s.page,p,fresh=s.page==0 && before.start==null && s.khatmas==0)
        if(next)noteStart(context,today)
        if(next && p==PAGES)khatmaCompleted(context,today)
        val result=when {
            !next -> s
            p==PAGES -> s.copy(page=0,khatmas=s.khatmas+1)
            else -> s.copy(page=p)
        }
        write(context,result)
        addToday(context,today,1)
        noteMushafPage(context)
        if(WorshipSettingsStore.read(context).enabled)remember(context,WorshipRecorder.onQuranRead(context,p,1,today),before,next && p==PAGES)
        return result
    }
    /** A page read for a shared khatma: it counts for the day and for the share, and never moves the person's own khatma. */
    @Synchronized fun readShared(context: Context,page: Int,family: String,today: LocalDate=WorshipDay.today(context)) {
        if(page !in 1..PAGES || FamilyStore.find(context,family)==null)return
        FamilyStore.change(context,family) {it.marked(page)}
        val before=snapshot(context,read(context),today)
        addToday(context,today,1)
        noteMushafPage(context)
        if(WorshipSettingsStore.read(context).enabled)remember(context,WorshipRecorder.onQuranRead(context,page,1,today,"k:$family:"),before,false)
        DayWidget.update(context)
    }
    /** Takes back a page of a shared khatma. */
    @Synchronized fun unreadShared(context: Context,page: Int,family: String,today: LocalDate=WorshipDay.today(context)) {
        val record=WorshipStore.entries(context,today).lastOrNull {it.id.startsWith("k:$family:") && it.from==page}
        if(record!=null) {
            addToday(context,today,-1)
            WorshipStore.remove(context,today,record.id)
            if(prefs(context).getString("undoId",null)==record.id)forgetUndo(context)
        }
        FamilyStore.change(context,family) {it.unmarked(page)}
        DayWidget.update(context)
    }
    private fun unmarkShared(context: Context,id: String,page: Int) {
        val family=id.split(':').takeIf {it.size==3 && it[0]=="k"}?.get(1) ?: return
        FamilyStore.change(context,family) {it.unmarked(page)}
    }
    /** Pages recorded in the mushaf reader in the last 30 minutes (to ask before counting outside reading). */
    fun recentMushafPages(context: Context): Int {
        val at=prefs(context).getLong("mushafAt",0)
        return if(System.currentTimeMillis()-at<30*60_000L) prefs(context).getInt("mushafRecent",0) else 0
    }
    private fun noteMushafPage(context: Context) {
        val recent=recentMushafPages(context)
        prefs(context).edit().putLong("mushafAt",System.currentTimeMillis()).putInt("mushafRecent",recent+1).apply()
    }
    /** Pages confirmed today in the reader, so a page is not recorded twice by accident. */
    fun readToday(context: Context,today: LocalDate=WorshipDay.today(context)): Set<Int> =
        WorshipStore.entries(context,today).filter {it.action==WorshipStore.QURAN_RANGE && it.count==1L}.map {it.from}.toSet()
    /** Those read today for the person's own khatma, apart from a shared one's. */
    fun ownPages(context: Context,today: LocalDate=WorshipDay.today(context)): Set<Int> =
        WorshipStore.entries(context,today).filter {it.action==WorshipStore.QURAN_RANGE && it.count==1L && it.id.startsWith("q:")}.map {it.from}.toSet()
    /** The khatma before a reading, so an undo restores it exactly. */
    private data class Before(val page: Int,val khatmas: Int,val planEnd: String?,val planDays: Int,val start: String?,val dayStart: Int)
    /** Also notes where the khatma stood as the day began, before the day's first reading moves it. */
    private fun snapshot(context: Context,s: State,today: LocalDate)=prefs(context).let {
        val began=dayStart(context,today) ?: (s.page-today(context,today)).coerceAtLeast(0).also {p->setDayStart(context,today,p)}
        Before(s.page,s.khatmas,it.getString("planEnd",null),it.getInt("planDays",0),it.getString("khatmaStart",null),began)
    }
    private fun remember(context: Context,id: String,b: Before,finished: Boolean)=prefs(context).edit().putString("undoId",id)
        .putInt("undoPage",b.page).putInt("undoKhatmas",b.khatmas).putInt("undoPlanDays",b.planDays).putBoolean("undoFinished",finished).putInt("undoDayStart",b.dayStart)
        .putString("undoPlanEnd",b.planEnd).putString("undoStart",b.start).putBoolean("undoFull",true).apply()
    private fun forgetUndo(context: Context)=prefs(context).edit().remove("undoId").apply()
    private fun dropKhatmaLog(context: Context) {
        val log=prefs(context).getString("khatmaLog",null).orEmpty().split(';').filter {it.isNotBlank()}
        prefs(context).edit().putString("khatmaLog",log.drop(1).joinToString(";")).remove("khatmaJustCompleted").apply()
    }
    /** Where the reader was last opened, and its text size. */
    /** Where "continue reading" leads, from everywhere: the page last open, or the khatma's next one. */
    fun lastViewed(context: Context)=prefs(context).getInt("viewed",0).let {if(it in 1..PAGES) it else read(context).page.plus(1).coerceIn(1,PAGES)}
    fun setLastViewed(context: Context,page: Int) {if(prefs(context).getInt("viewed",0)!=page)prefs(context).edit().putInt("viewed",page.coerceIn(1,PAGES)).apply()}
    /** Record a page by itself after it has been read (on by default); see [dwell]. */
    fun autoRecord(context: Context)=prefs(context).getBoolean("autoRecord",true)
    fun setAutoRecord(context: Context,on: Boolean)=prefs(context).edit().putBoolean("autoRecord",on).apply()
    /** Seconds on a page before moving to the next one counts it as read; quick flicking never does. */
    val DWELL=3..300
    fun dwell(context: Context)=prefs(context).getInt("dwell",20).coerceIn(DWELL)
    fun setDwell(context: Context,seconds: Int)=prefs(context).edit().putInt("dwell",seconds.coerceIn(DWELL)).apply()
    /** From the end of one juz to the end of the next (a juz is not always twenty pages); in the middle of one, twenty. */
    fun wholeJuz(context: Context): Int {
        val at=read(context).page
        val ends=(1..30).map {org.najwa.core.juzPages(it).last}
        return if(at==0 || at in ends) (ends.firstOrNull {it>at} ?: PAGES)-at else 20
    }

    /** Today's portion: pages read today against the daily goal. */
    data class Wird(val read: Int,val goal: Int) {
        val left get()=(goal-read).coerceAtLeast(0)
        val done get()=read>=goal
    }
    fun wird(context: Context,today: LocalDate=WorshipDay.today(context))=Wird(today(context,today),read(context).goal)
    /** Pages per day for a khatma in [days] days. */
    fun pagesFor(days: Int)=(PAGES+days-1)/days.coerceAtLeast(1)
    /** The day the khatma ends at the current pace: today's remaining portion first, then the full goal every day. */
    fun finishDate(context: Context,today: LocalDate=WorshipDay.today(context)): LocalDate {
        planEnd(context,today)?.let {return it}
        val s=read(context)
        val remaining=PAGES-s.page
        val left=wird(context,today).left
        if(remaining<=left)return today
        return today.plusDays(((remaining-left+s.goal-1)/s.goal).toLong())
    }
    /** Takes back the last reading recorded today: the page, the day's count and its worship record. */
    @Synchronized fun undoLast(context: Context,today: LocalDate=WorshipDay.today(context)): State? {
        val last=WorshipRecorder.lastQuranRange(context,today) ?: return null
        return undo(context,last,today)
    }
    /** Takes back one page recorded today, whichever it was. */
    @Synchronized fun undoPage(context: Context,page: Int,today: LocalDate=WorshipDay.today(context)): State? {
        val r=WorshipStore.entries(context,today).filter {it.action==WorshipStore.QURAN_RANGE && it.from==page && it.count==1L}
            // The person's own reading first: a shared khatma's page is taken back from its own reader.
            .let {l->l.lastOrNull {it.id.startsWith("q:")} ?: l.lastOrNull()} ?: return null
        return undo(context,r,today)
    }
    private fun undo(context: Context,r: WorshipStore.Entry,today: LocalDate): State {
        val s=read(context);val store=prefs(context)
        val pages=r.count.toInt()
        val result=when {
            store.getString("undoId",null)==r.id -> {
                if(store.getBoolean("undoFull",false)) {
                    store.edit().apply {
                        store.getString("undoPlanEnd",null)?.let {putString("planEnd",it).putInt("planDays",store.getInt("undoPlanDays",0))} ?: remove("planEnd").remove("planDays")
                        store.getString("undoStart",null)?.let {putString("khatmaStart",it)} ?: remove("khatmaStart")
                    }.apply()
                    if(store.getBoolean("undoFinished",false)) {dropKhatmaLog(context);setDayStart(context,today,store.getInt("undoDayStart",0))}
                }
                forgetUndo(context)
                s.copy(page=store.getInt("undoPage",s.page),khatmas=store.getInt("undoKhatmas",s.khatmas))
            }
            r.id.startsWith("k:") -> s
            // The khatma this page completed today is taken back with it: to the last page, with the khatma's start.
            r.from-1+pages>=PAGES && khatmaLog(context).firstOrNull()?.first==today && s.khatmas>0 -> {
                khatmaLog(context).first().second?.let {store.edit().putString("khatmaStart",today.minusDays(it-1L).toString()).apply()}
                dropKhatmaLog(context)
                s.copy(page=(r.from-1).coerceIn(0,PAGES-1),khatmas=s.khatmas-1)
            }
            // The mark falls back to the last page still read in a row before it.
            s.page==r.from-1+pages -> s.copy(page=r.from-1)
            else -> s
        }
        write(context,result)
        addToday(context,today,-pages)
        WorshipStore.remove(context,today,r.id)
        unmarkShared(context,r.id,r.from)
        DayWidget.update(context)
        return result
    }
    /** "I reached page…": moves the khatma's mark without counting the pages as read. */
    @Synchronized fun moveTo(context: Context,page: Int,today: LocalDate=WorshipDay.today(context)): State {
        val old=read(context)
        val result=old.copy(page=page.coerceIn(0,PAGES-1))
        // The day's beginning moves with the mark, whatever else was read today apart from the khatma.
        val began=dayStart(context,today)?.let {it+result.page-old.page} ?: (result.page-today(context,today))
        setDayStart(context,today,began.coerceIn(0,result.page))
        // «Continue» goes on from here too, not from the page last opened.
        prefs(context).edit().remove("viewed").apply()
        write(context,result)
        forgetUndo(context)
        if(result.page>0)noteStart(context,today)
        return result
    }
    private fun addToday(context: Context,today: LocalDate,pages: Int) {
        val days=DayCounts.parse(prefs(context).getString("days",null)).toMutableMap()
        days[today]=((days[today] ?: 0)+pages).coerceAtLeast(0)
        prefs(context).edit().putString("days",DayCounts.format(days,today,400)).apply()
    }
    fun days(context: Context)=DayCounts.parse(prefs(context).getString("days",null))
    fun today(context: Context,today: LocalDate=WorshipDay.today(context))=days(context)[today] ?: 0
    fun streak(context: Context,today: LocalDate=WorshipDay.today(context))=DayCounts.streak(days(context).filterValues {it>0}.keys,today)
    /** The longest run of days with reading, among those kept. */
    fun best(context: Context): Int {
        val read=days(context).filterValues {it>0}.keys.sorted()
        var best=0;var run=0;var last: LocalDate?=null
        read.forEach {d->run=if(last?.plusDays(1)==d) run+1 else 1;best=maxOf(best,run);last=d}
        return best
    }
    /** Pages read over the last [n] days, today with them. */
    fun pagesOver(context: Context,n: Int,today: LocalDate=WorshipDay.today(context))=
        days(context).filterKeys {!it.isBefore(today.minusDays(n-1L)) && !it.isAfter(today)}.values.sum()
}

/** Juz (1–30) of a page in the Madinah mushaf: each starts 20 pages after the one before (two of them one page later). */
fun juzOfPage(page: Int): Int = ((page-2-(if(page==62 || page==502) 1 else 0))/20+1).coerceIn(1,30)
