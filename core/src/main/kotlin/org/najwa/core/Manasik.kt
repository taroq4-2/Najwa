package org.najwa.core

import java.time.LocalDate

/**
 * The rites of Umrah and Hajj in order, with what is narrated to be said in them.
 * Supplications: Hisn al-Muslim, chapters 115 to 121, with its hadith numbers. Order and description: Ibn Uthaymeen's
 * "Sifat al-Hajj wal-Umrah" as published by islamqa.info (answers 154979 and 31822).
 */
object Manasik {
    /** The three ways of performing Hajj. */
    enum class Kind {TAMATTU,IFRAD,QIRAN}
    /** Where in the journey a rite falls, with its day of Dhu al-Hijjah. */
    enum class Part(val hijriDay: Int?=null) {UMRAH,ARRIVAL,DAY8(8),DAY9(9),DAY10(10),DAY11(11),DAY12(12),DAY13(13),FAREWELL}
    /** Rounds of tawaf and sa'i are seven; seven pebbles at the last jamrah, and seven at each of the three on the days after. */
    enum class Rite(val count: Int=0) {
        IHRAM,ENTER,TAWAF(7),MAQAM,SAI(7),HAIR,HAJJ_IHRAM,MINA,ARAFAH,MUZDALIFAH,AQABAH(7),HADY,IFADAH(7),JAMARAT(21),FAREWELL(7);
        val isStones get()=this==AQABAH || this==JAMARAT
        val isTawaf get()=this==TAWAF || this==IFADAH || this==FAREWELL
    }
    data class Step(val part: Part, val rite: Rite) {
        val id get()="${part.name}.${rite.name}"
        companion object {
            fun of(id: String): Step? = runCatching {Step(Part.valueOf(id.substringBefore('.')),Rite.valueOf(id.substringAfter('.')))}.getOrNull()
        }
    }
    /** What is said: its text, how many times, and where it is narrated. */
    data class Words(val text: String, val count: Int, val source: String)

    fun steps(s: ManasikState): List<Step> {
        val umrah=listOf(Rite.IHRAM,Rite.ENTER,Rite.TAWAF,Rite.MAQAM,Rite.SAI,Rite.HAIR).map {Step(Part.UMRAH,it)}
        if(!s.hajj) return umrah
        return buildList {
            // Tamattu is a whole Umrah, then Hajj from the eighth. The others stay in ihram from their arrival.
            if(s.kind==Kind.TAMATTU) {addAll(umrah);add(Step(Part.DAY8,Rite.HAJJ_IHRAM))}
            else addAll(listOf(Rite.IHRAM,Rite.ENTER,Rite.TAWAF,Rite.MAQAM,Rite.SAI).filter {it!=Rite.SAI || !s.saiLater}.map {Step(Part.ARRIVAL,it)})
            addAll(listOf(Step(Part.DAY8,Rite.MINA),Step(Part.DAY9,Rite.ARAFAH),Step(Part.DAY9,Rite.MUZDALIFAH),Step(Part.DAY10,Rite.AQABAH)))
            if(s.kind!=Kind.IFRAD) add(Step(Part.DAY10,Rite.HADY))
            addAll(listOf(Step(Part.DAY10,Rite.HAIR),Step(Part.DAY10,Rite.IFADAH)))
            // In ifrad and qiran one sa'i is enough: made on arrival, or left until after the tawaf of Hajj.
            if(s.kind==Kind.TAMATTU || s.saiLater || Step(Part.ARRIVAL,Rite.SAI).id !in s.done) add(Step(Part.DAY10,Rite.SAI))
            addAll(listOf(Step(Part.DAY11,Rite.JAMARAT),Step(Part.DAY12,Rite.JAMARAT)))
            if(s.late) add(Step(Part.DAY13,Rite.JAMARAT))
            add(Step(Part.FAREWELL,Rite.FAREWELL))
        }
    }

    private const val TAHLIL="لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ، وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ"
    private const val BOOK="صفة الحج والعمرة لابن عثيمين"
    val talbiyah=Words("لَبَّيْكَ اللَّهُمَّ لَبَّيْكَ، لَبَّيْكَ لَا شَرِيكَ لَكَ لَبَّيْكَ، إِنَّ الْحَمْدَ وَالنِّعْمَةَ لَكَ وَالْمُلْكَ، لَا شَرِيكَ لَكَ",1,"البخاري ١٥٤٩ · مسلم ١١٨٤")
    /** Between the Yemeni corner and the Black Stone. */
    val corners=Words("رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ",1,"البقرة ٢٠١ · أبو داود ١٨٩٢")
    val takbir=Words("اللَّهُ أَكْبَرُ",1,"البخاري ١٦١٣")

    /** What is said in a rite. Nothing is set for each round of tawaf or sa'i, and the app says so. */
    fun words(step: Step, s: ManasikState): List<Words> = when(step.rite) {
        Rite.IHRAM -> {
            val intent=when {
                step.part!=Part.ARRIVAL -> "لَبَّيْكَ اللَّهُمَّ عُمْرَةً"
                s.kind==Kind.QIRAN -> "لَبَّيْكَ اللَّهُمَّ بِحَجَّةٍ وَعُمْرَةٍ"
                else -> "لَبَّيْكَ اللَّهُمَّ حَجًّا"
            }
            listOf(Words(intent,1,BOOK),talbiyah)
        }
        Rite.HAJJ_IHRAM -> listOf(Words("لَبَّيْكَ اللَّهُمَّ حَجًّا",1,BOOK),talbiyah)
        Rite.ENTER -> listOf(Words("بِسْمِ اللَّهِ، وَالصَّلَاةُ وَالسَّلَامُ عَلَى رَسُولِ اللَّهِ، اللَّهُمَّ اغْفِرْ لِي ذُنُوبِي، وَافْتَحْ لِي أَبْوَابَ رَحْمَتِكَ، أَعُوذُ بِاللَّهِ الْعَظِيمِ، وَبِوَجْهِهِ الْكَرِيمِ، وَبِسُلْطَانِهِ الْقَدِيمِ، مِنَ الشَّيْطَانِ الرَّجِيمِ",1,BOOK))
        Rite.TAWAF,Rite.IFADAH,Rite.FAREWELL -> listOf(takbir,corners)
        Rite.SAI -> listOf(
            Words("إِنَّ الصَّفَا وَالْمَرْوَةَ مِنْ شَعَائِرِ اللَّهِ، أَبْدَأُ بِمَا بَدَأَ اللَّهُ بِهِ",1,"البقرة ١٥٨ · مسلم ١٢١٨"),
            Words("$TAHLIL، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ، أَنْجَزَ وَعْدَهُ، وَنَصَرَ عَبْدَهُ، وَهَزَمَ الْأَحْزَابَ وَحْدَهُ",3,"مسلم ١٢١٨"))
        Rite.MINA -> listOf(talbiyah)
        Rite.ARAFAH -> listOf(Words(TAHLIL,1,"الترمذي ٣٥٨٥"),talbiyah)
        Rite.AQABAH,Rite.JAMARAT -> listOf(Words("اللَّهُ أَكْبَرُ",1,"البخاري ١٧٥١ · مسلم ١٢١٨"))
        Rite.MAQAM,Rite.HAIR,Rite.MUZDALIFAH,Rite.HADY -> emptyList()
    }

    /** The eighth of Dhu al-Hijjah of this Hajj, or of the next one. By calculation: the announced sighting comes first.
     * [underWay]: a journey already begun keeps its dates for a week after its last day. */
    fun eighth(today: LocalDate, p: Preferences, underWay: Boolean=false): LocalDate? {
        val day=hijriDay(today,p)
        if(hijriMonth(today,p)==12 && day!=null && day<=(if(underWay) 20 else 13)) return today.plusDays(8L-day)
        return (1L..385L).asSequence().map {today.plusDays(it)}.firstOrNull {hijriDay(it,p)==8 && hijriMonth(it,p)==12}
    }
}

/** How far the person has come. Kept on the device with the rest of their worship. */
data class ManasikState(
    val hajj: Boolean=false, val kind: Manasik.Kind=Manasik.Kind.TAMATTU,
    /** Staying for the thirteenth. */
    val late: Boolean=false,
    val done: Set<String> = emptySet(),
    /** Rounds or pebbles counted so far, by the rite's id. */
    val counts: Map<String,Int> = emptyMap(),
    /** In ifrad and qiran: the sa'i of Hajj left until after the tawaf of ifadah. */
    val saiLater: Boolean = false,
) {
    fun count(step: Manasik.Step)=(counts[step.id] ?: 0).coerceIn(0,step.rite.count)
    /** The first rite not yet done. */
    val next get()=Manasik.steps(this).firstOrNull {it.id !in done}
    val started get()=done.isNotEmpty() || counts.values.any {it>0}

    /** One round or pebble more; the last one finishes the rite. */
    fun tap(step: Manasik.Step): ManasikState {
        val n=count(step)
        if(n>=step.rite.count) return this
        return copy(counts=counts+(step.id to n+1),done=if(n+1==step.rite.count) done+step.id else done)
    }
    /** The last one taken back: the rite is open again. */
    fun untap(step: Manasik.Step): ManasikState {
        val n=count(step)
        return if(n==0) this else copy(counts=counts+(step.id to n-1),done=done-step.id)
    }
    fun with(step: Manasik.Step, finished: Boolean) = if(finished) copy(done=done+step.id) else
        // A full count opened again starts afresh; one cut short goes on from where it was.
        copy(done=done-step.id,counts=if(step.rite.count>0 && count(step)==step.rite.count) counts-step.id else counts)
    /** A new journey of the same kind. */
    fun restarted() = copy(done=emptySet(),counts=emptyMap(),saiLater=false)
    /** Only what the app itself could have written. */
    fun sanitized() = copy(done=done.filterTo(mutableSetOf()) {Manasik.Step.of(it)!=null},
        counts=counts.mapNotNull {(id,n)->Manasik.Step.of(id)?.takeIf {it.rite.count>0}?.let {id to n.coerceIn(0,it.rite.count)}}.toMap())
}
