package org.najwa.app.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.DecimalFormatSymbols
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.ZakatStore
import org.najwa.app.platform.hijriLabel
import org.najwa.app.platform.say
import org.najwa.core.*

/**
 * A typed or pasted amount: Arabic, Persian or Latin digits. "10,000" is ten thousand and "10.5" ten and a half; where the
 * comma is the decimal mark ([decimalComma]) the two change places.
 */
internal fun parseAmount(text: String,decimalComma: Boolean=false): Double {
    val s=buildString {
        text.forEach {ch->
            val d=Character.digit(ch,10)
            when {
                d>=0 -> append('0'+d)
                ch==',' || ch=='،' -> append(',')
                ch=='.' || ch=='٫' -> append(ch)
            }
        }
    }
    fun value(whole: String,part: String)=(whole.filter(Char::isDigit)+"."+part.filter(Char::isDigit)+"0").let {if(it.startsWith(".")) "0$it" else it}.toDoubleOrNull()?.takeIf {it.isFinite()} ?: 0.0
    s.indexOf('٫').let {i->if(i>=0) return value(s.substring(0,i),s.substring(i+1))}
    val i=s.indexOfLast {!it.isDigit()}
    if(i<0) return value(s,"")
    val mark=s[i];val before=s.substring(0,i);val after=s.substring(i+1)
    // The same mark again and again parts the thousands; two different ones: the last is the decimal.
    if(before.any {!it.isDigit()}) return if(mark in before) value(s,"") else value(before,after)
    if(mark==(if(decimalComma) '.' else ',') && after.length==3 && before.length in 1..3 && before[0]!='0') return value(s,"")
    return value(before,after)
}
private fun decimalComma(locale: Locale)=DecimalFormatSymbols.getInstance(locale).decimalSeparator==','

/** An amount with two decimals at most and grouped thousands, in the chosen digits. [up]: what is owed is never shown a little short. */
internal fun moneyText(context: Context,v: Double,currency: String="",up: Boolean=false): String {
    val f=java.text.NumberFormat.getNumberInstance(Locale.US).apply {maximumFractionDigits=if(v>=1000) 0 else 2;minimumFractionDigits=0;if(up)roundingMode=RoundingMode.UP}
    return Counts.digits(context,f.format(if(up) Math.round(v*10_000)/10_000.0 else v))+if(currency.isBlank()) "" else " $currency"
}
@Composable internal fun money(v: Double,currency: String="",up: Boolean=false): String = moneyText(LocalContext.current,v,currency,up)

private fun ZakatInput.gold(k: Int)=when(k) {24->gold24;22->gold22;18->gold18;else->gold21}
private fun ZakatInput.withGold(k: Int,v: Double)=when(k) {24->copy(gold24=v);22->copy(gold22=v);18->copy(gold18=v);else->copy(gold21=v)}

/** The zakat calculator: money and gold first, the rest folded, the zakat year with its reminder, and what was given. */
@Composable fun ZakatScreen(p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var input by remember {mutableStateOf(ZakatStore.load(context))}
    fun update(next: ZakatInput) {input=next;ZakatStore.save(context,next)}
    // The karat most people save in; the other karats wait in the optional part.
    var karat by remember {mutableIntStateOf(ZakatStore.karat(context))}
    var ownPrice by remember {mutableStateOf(ZakatStore.ownPrice(context))}
    // Something already entered beyond the essentials stays in sight.
    var more by rememberSaveable {mutableStateOf(input.silver+input.trade+input.receivable+input.debts>0 || ZakatStore.KARATS.any {it!=karat && input.gold(it)>0})}
    var paid by remember {mutableStateOf(ZakatStore.paid(context))}
    var given by rememberSaveable {mutableDoubleStateOf(0.0)}
    var askClear by remember {mutableStateOf(false)}
    var doomed by remember {mutableStateOf<ZakatStore.Paid?>(null)}
    val r=remember(input) {Zakat.of(input)}
    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.z22_title),stringResource(R.string.z22_intro))

    // What is due, first: it answers the question the person came with.
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=26,selected=r.reached) {
        Column(Modifier.padding(20.dp).semantics(mergeDescendants=true) {liveRegion=LiveRegionMode.Polite},verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.z22_due),color=c.secondary,fontSize=13.sp)
            @Composable fun Say(id: Int)=Text(stringResource(id),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,lineHeight=25.sp)
            when {
                r.total==0.0 && r.missing==null && r.nisab==null -> Say(R.string.z22_need_price)
                !r.reached && r.missing!=null -> Say(if(r.missing==ZakatResult.Metal.SILVER) R.string.z22_missing_silver else R.string.z22_missing_gold)
                r.nisab==null -> Say(R.string.z22_need_price)
                r.reached -> FitText(money(r.due,input.currency,up=true),color=c.mint,size=34f,bold=true)
                else -> Say(R.string.z22_below)
            }
            Row(Modifier.height(IntrinsicSize.Min),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Fact(stringResource(R.string.z22_total),money(r.total,input.currency),Modifier.weight(1f).fillMaxHeight())
                Fact(stringResource(R.string.z22_nisab),r.nisab?.let {money(it,input.currency)} ?: "—",Modifier.weight(1f).fillMaxHeight())
            }
            if(r.reached && r.missing!=null)Text(stringResource(if(r.missing==ZakatResult.Metal.SILVER) R.string.z22_silver_unpriced else R.string.z22_gold_unpriced),color=c.amber,fontSize=12.sp)
            r.nisab?.takeIf {!r.reached && r.missing==null && r.total>0}?.let {Text(stringResource(R.string.z22_left_to_nisab,money(it-r.total,input.currency)),color=c.secondary,fontSize=12.sp)}
        }
    }

    // What nearly everyone needs: money, gold and today's gold price.
    ZakatGroup(stringResource(R.string.z22_essentials),stringResource(R.string.z22_essentials_help)) {
        AmountField(stringResource(R.string.z22_cash),input.cash) {update(input.copy(cash=it))}
        Small(stringResource(R.string.z22_money_help))
        key(karat) {AmountField(stringResource(R.string.z22_gold_grams),input.gold(karat)) {update(input.withGold(karat,it))}}
        Text(stringResource(R.string.z22_karat_label),color=c.text,fontSize=14.sp)
        Segments(ZakatStore.KARATS,karat,{digits(it)}) {k->
            // The grams follow the karat being put right; when both are filled, the other one stays in sight below.
            val old=input.gold(karat)
            if(old>0 && k!=karat) {if(input.gold(k)==0.0) update(input.withGold(k,old).withGold(karat,0.0)) else more=true}
            karat=k;ZakatStore.setKarat(context,k)
        }
        Small(stringResource(R.string.z22_karat_move_help))
        Small(stringResource(R.string.z22_gold_help))
        if(ownPrice && karat!=24)key("own$karat") {AmountField(stringResource(R.string.z22_gold_price_karat,karat),Math.round(input.goldPrice*karat/24*10_000)/10_000.0) {update(input.copy(goldPrice=it*24/karat))}}
        else AmountField(stringResource(R.string.z22_gold_price),input.goldPrice) {update(input.copy(goldPrice=it))}
        if(karat!=24)SwitchRow(stringResource(R.string.z22_price_own_karat,karat),ownPrice) {ownPrice=it;ZakatStore.setOwnPrice(context,it)}
        // Asked for only when the answer needs it: silver has the lower nisab.
        if(r.missing==ZakatResult.Metal.SILVER || input.silverPrice>0 || input.silver>0 || input.basis==NisabBasis.SILVER)
            AmountField(stringResource(R.string.z22_silver_price),input.silverPrice) {update(input.copy(silverPrice=it))}
        Small(stringResource(R.string.z22_prices_help))
    }
    HawlCard(p,if(r.missing==null) r.due else 0.0,input.currency,onSave)

    // The rest, for those who have it: closed until asked for.
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(horizontal=18.dp,vertical=6.dp)) {
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).clickable(role=Role.Button) {more=!more}.heightIn(min=60.dp).semantics {if(more) collapse {more=false;true} else expand {more=true;true}},verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.z22_more),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                    Text(stringResource(R.string.z22_more_help),color=c.secondary,fontSize=12.sp)
                }
                Glyph("down",c.secondary,Modifier.size(16.dp).rotate(if(more) 180f else 0f))
            }
            if(more)Column(Modifier.padding(bottom=14.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(input.currency,{update(input.copy(currency=it.take(8)))},label={Text(stringResource(R.string.z22_currency))},singleLine=true,modifier=Modifier.fillMaxWidth())
                AmountField(stringResource(R.string.z22_trade),input.trade) {update(input.copy(trade=it))}
                AmountField(stringResource(R.string.z22_receivable),input.receivable) {update(input.copy(receivable=it))}
                AmountField(stringResource(R.string.z22_debts_now),input.debts) {update(input.copy(debts=it))}
                Small(stringResource(R.string.z22_debts_help))
                HorizontalDivider(color=c.border)
                ZakatStore.KARATS.filter {it!=karat}.forEach {k->key(k) {AmountField(stringResource(R.string.z22_karat,k),input.gold(k)) {update(input.withGold(k,it))}}}
                if(r.pureGold>0)Text(stringResource(R.string.z22_pure_gold,money(r.pureGold)),color=accent("amber").ink,fontSize=13.sp)
                AmountField(stringResource(R.string.z22_silver),input.silver) {update(input.copy(silver=it))}
                HorizontalDivider(color=c.border)
                Text(stringResource(R.string.z22_basis),color=c.text,fontSize=14.sp,fontWeight=FontWeight.Bold)
                Segments(NisabBasis.entries,input.basis,{stringResource(when(it) {NisabBasis.LOWER->R.string.z22_basis_lower;NisabBasis.GOLD->R.string.z22_basis_gold;NisabBasis.SILVER->R.string.z22_basis_silver})}) {update(input.copy(basis=it))}
                Small(stringResource(R.string.z22_basis_help))
            }
        }
    }
    if(r.reached)Box(Modifier.padding(bottom=14.dp)) {Action(stringResource(R.string.z22_share),Modifier.fillMaxWidth()) {
        shareText(context,listOfNotNull(context.say(R.string.z22_title),context.say(R.string.z22_total)+": "+moneyText(context,r.total,input.currency),
            context.say(R.string.z22_due)+": "+moneyText(context,r.due,input.currency,up=true),
            r.missing?.let {context.say(if(it==ZakatResult.Metal.SILVER) R.string.z22_silver_unpriced else R.string.z22_gold_unpriced)}).joinToString("\n"))
    }}

    // What was given: one touch with the amount worked out, and what is left of it.
    ZakatGroup(stringResource(R.string.zakat_paid_23),stringResource(R.string.zakat_paid_help_23)) {
        val since=remember(p.zakatHawl,p.zakatSince) {yearStart(p)}
        val sum=paid.filter {it.currency==input.currency && dayOf(it.at)>=since}.sumOf {it.amount}
        if(sum>0 && r.reached && r.missing==null) {
            val left=(r.due-sum).coerceAtLeast(0.0)
            Row(Modifier.height(IntrinsicSize.Min),horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                Fact(stringResource(R.string.zakat_given_23),money(sum,input.currency),Modifier.weight(1f).fillMaxHeight())
                Fact(stringResource(R.string.zakat_left_23),money(left,input.currency,up=true),Modifier.weight(1f).fillMaxHeight())
            }
        }
        val rest=if(r.reached && r.missing==null) BigDecimal(maxOf(r.due-sum,0.0)-.000001).setScale(2,RoundingMode.CEILING).toDouble().coerceAtLeast(0.0) else 0.0
        if(rest>0 && given==0.0)TextButton(onClick={given=rest},contentPadding=PaddingValues(horizontal=4.dp)) {Text(stringResource(R.string.zakat_paid_fill_23,money(rest,input.currency,up=true)),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)}
        key(paid.size) {AmountField(stringResource(R.string.zakat_paid_amount_23),given) {given=it}}
        MainButton(stringResource(R.string.zakat_paid_add_23),"check",enabled=given>0) {
            paid=paid+ZakatStore.Paid(System.currentTimeMillis(),given,input.currency);ZakatStore.setPaid(context,paid);given=0.0}
        var whole by rememberSaveable {mutableStateOf(false)}
        if(paid.size>12 && !whole)TextButton(onClick={whole=true},contentPadding=PaddingValues(horizontal=4.dp)) {Text(stringResource(R.string.show_all_23),color=c.mint)}
        paid.asReversed().take(if(whole) paid.size else 12).forEach {x->
            Row(verticalAlignment=Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(money(x.amount,x.currency),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
                    Text(dayText(context,dayOf(x.at),"dMMMMyyyy"),color=c.secondary,fontSize=12.sp)
                }
                val remove=stringResource(R.string.zakat_paid_remove_23)
                Box(Modifier.size(48.dp).clip(CircleShape).clickable(role=Role.Button) {doomed=x}.semantics {contentDescription=remove},contentAlignment=Alignment.Center) {Glyph("trash",c.secondary,Modifier.size(17.dp))}
            }
        }
    }
    TextButton(onClick={askClear=true},modifier=Modifier.fillMaxWidth()) {Text(stringResource(R.string.zakat_clear_23),color=accent("coral").ink)}
    Text(stringResource(R.string.z22_note),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=10.dp))
    if(askClear)AskDialog(stringResource(R.string.zakat_clear_23),stringResource(R.string.zakat_clear_help_23),stringResource(R.string.zakat_clear_23),{askClear=false}) {update(ZakatInput(currency=input.currency))}
    doomed?.let {x->AskDialog(stringResource(R.string.zakat_paid_remove_23),money(x.amount,x.currency),stringResource(R.string.zakat_paid_remove_23),{doomed=null}) {paid=paid-x;ZakatStore.setPaid(context,paid)}}
}
private fun dayOf(at: Long)=Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault()).toLocalDate()
/** The calendar's day, not the prayer day: before Fajr Najwa's day is still yesterday, a year's reckoning is not. */
private fun civilToday(): LocalDate = LocalDate.now()
/** The last day the hawl came round, up to today: what is given since belongs to this year. */
private fun yearStart(p: Preferences): LocalDate {
    val today=civilToday()
    if(Zakat.cleanHawl(p.zakatHawl)==0)return today.minusDays(354)
    return (0L..400L).map {today.minusDays(it)}.firstOrNull {zakatDue(it,p.copy(zakatSince=0))} ?: today.minusDays(354)
}

@Composable private fun ZakatGroup(title: String,help: String,content: @Composable ColumnScope.()->Unit) {
    val c=LocalPalette.current
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp)) {
        Column(Modifier.padding(18.dp),verticalArrangement=Arrangement.spacedBy(8.dp)) {
            Text(title,color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold,modifier=Modifier.semantics {heading()})
            Small(help)
            content()
        }
    }
}
@Composable private fun Small(text: String)=Text(text,color=LocalPalette.current.secondary,fontSize=12.sp,lineHeight=18.sp)
@Composable private fun Fact(label: String,value: String,modifier: Modifier) {
    val c=LocalPalette.current
    Column(modifier.background(c.selected,RoundedCornerShape(16.dp)).padding(12.dp),verticalArrangement=Arrangement.spacedBy(2.dp)) {
        Text(label,color=c.secondary,fontSize=12.sp)
        FitText(value,color=c.text,size=15f,bold=true)
    }
}

/** An amount typed as text and kept as a number; changed from outside (the grams moved to another karat), it says so. */
@Composable private fun AmountField(label: String,value: Double,modifier: Modifier=Modifier.fillMaxWidth(),onChange: (Double)->Unit) {
    val context=LocalContext.current
    val comma=decimalComma(LocalConfiguration.current.locales[0])
    // 19.99, not 19.98999999: as it would be typed here.
    fun plain(v: Double): String = if(v==0.0) "" else Counts.digits(context,BigDecimal(v).setScale(4,RoundingMode.HALF_UP).stripTrailingZeros().toPlainString().let {if(comma) it.replace('.',',') else it})
    var text by rememberSaveable {mutableStateOf(plain(value))}
    LaunchedEffect(value) {if(kotlin.math.abs(parseAmount(text,comma)-value)>.00005)text=plain(value)}
    OutlinedTextField(text,{text=it.take(18);onChange(parseAmount(text,comma))},label={Text(label)},singleLine=true,
        keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Decimal,imeAction=ImeAction.Next),modifier=modifier)
}

/**
 * The zakat year: from the day the money was owned (a purchase, or reaching the nisab), one Hijri year on, with a
 * reminder that morning every year saying the amount last worked out.
 */
@Composable private fun HawlCard(p: Preferences,due: Double,currency: String,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val today=civilToday()
    val hawl=Zakat.cleanHawl(p.zakatHawl)
    val ask=rememberNotificationAsk()
    var pick by remember {mutableStateOf(false)}
    var ending by remember {mutableStateOf(false)}
    var manual by rememberSaveable {mutableStateOf(false)}
    // A year or more has already gone by since the day just picked.
    var passed by remember {mutableStateOf(false)}
    fun set(d: LocalDate) {
        val m=hijriMonth(d,p);val day=hijriDay(d,p)
        if(m!=null && day!=null) {passed=today.toEpochDay()-d.toEpochDay()>=354;onSave(p.copy(zakatHawl=m*100+minOf(day,30),zakatSince=d.toEpochDay().toInt().coerceAtLeast(0)));ask()}
    }
    // A Hijri day set by hand belongs to no year in particular.
    fun byHand(h: Int) {passed=false;onSave(p.copy(zakatHawl=h,zakatSince=0))}
    val start=remember(hawl,p.zakatSince,today,p.hijriOffset) {when {
        hawl==0 -> today
        p.zakatSince>0 -> minOf(LocalDate.ofEpochDay(p.zakatSince.toLong()),today)
        else -> (0L..400L).map {today.minusDays(it)}.firstOrNull {zakatDue(it,p)} ?: today
    }}
    ZakatGroup(stringResource(R.string.z22_hawl),stringResource(R.string.z22_hawl_date_help)) {
        // The day it was owned, picked on the calendar people know; Najwa keeps its Hijri day.
        val label=stringResource(R.string.z22_hawl_date)
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(c.selected).clickable(role=Role.Button) {pick=true}.heightIn(min=56.dp).padding(horizontal=14.dp,vertical=8.dp),
            verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp)) {
            Glyph("calendar",c.mint,Modifier.size(20.dp))
            Column(Modifier.weight(1f)) {
                Text(label,color=c.secondary,fontSize=12.sp)
                Text(if(hawl>0) dayText(context,start,"dMMMMyyyy") else stringResource(R.string.zakat_pick_23),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
            }
            Glyph("chevron",c.secondary,Modifier.size(15.dp))
        }
        if(hawl>0) {
            val months=hijriMonthNames()
            val month=when(hawl/100) {11->stringResource(R.string.z22_hm_11_in);12->stringResource(R.string.z22_hm_12_in);else->months[hawl/100-1]}
            Text(stringResource(R.string.z22_hawl_on,digits(hawl%100),month),color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold)
            if(zakatDue(today,p))NoteRow(stringResource(R.string.z22_reminder_title),good=true) else if(passed)NoteRow(stringResource(R.string.z22_hawl_passed))
            val next=remember(hawl,today,p.hijriOffset,p.zakatSince) {(1L..800L).map {today.plusDays(it)}.firstOrNull {zakatDue(it,p)}}
            if(next!=null)Column(Modifier.fillMaxWidth().background(c.selected,RoundedCornerShape(16.dp)).padding(12.dp),verticalArrangement=Arrangement.spacedBy(4.dp)) {
                Text(stringResource(R.string.z22_hawl_next,context.hijriLabel(next,p.hijriOffset),digits((next.toEpochDay()-today.toEpochDay()).toInt())),color=c.text,fontSize=13.sp)
                Text(dayText(context,next,"dMMMMyyyy"),color=c.secondary,fontSize=12.sp)
                if(due>0)Text(stringResource(R.string.z22_hawl_amount,money(due,currency,up=true)),color=c.mint,fontSize=13.sp,fontWeight=FontWeight.Bold)
            }
            Small(stringResource(R.string.z22_hawl_reminder))
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(role=Role.Button) {manual=!manual}.heightIn(min=48.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(stringResource(R.string.z22_hawl_manual),Modifier.weight(1f),color=c.text,fontSize=14.sp);Glyph("down",c.secondary,Modifier.size(15.dp).rotate(if(manual) 180f else 0f))
            }
            if(manual) {
                MenuRow(stringResource(R.string.z22_hawl),(1..12).toList(),hawl/100,{months[it-1]}) {byHand(it*100+hawl%100)}
                StepRow(stringResource(R.string.z22_hawl_day),hawl%100,1..30,label={digits(it)}) {byHand(hawl/100*100+it)}
            }
            TextButton(onClick={ending=true},contentPadding=PaddingValues(horizontal=4.dp)) {Text(stringResource(R.string.z22_hawl_off),color=accent("coral").ink)}
        } else OutlinedButton({set(today)},Modifier.fillMaxWidth().heightIn(min=48.dp)) {Text(stringResource(R.string.z22_hawl_today),color=c.mint)}
    }
    if(ending)AskDialog(stringResource(R.string.z22_hawl_off),stringResource(R.string.zakat_hawl_ask_23),stringResource(R.string.z22_hawl_off),{ending=false}) {byHand(0)}
    if(pick)DayPicker(start,today.minusYears(60)..today,{pick=false}) {pick=false;set(it)}
}

/** The twelve Hijri months, Muharram first. */
@Composable internal fun hijriMonthNames()=listOf(R.string.z22_hm_1,R.string.z22_hm_2,R.string.z22_hm_3,R.string.z22_hm_4,R.string.z22_hm_5,R.string.z22_hm_6,
    R.string.z22_hm_7,R.string.z22_hm_8,R.string.z22_hm_9,R.string.z22_hm_10,R.string.z22_hm_11,R.string.z22_hm_12).map {stringResource(it)}
