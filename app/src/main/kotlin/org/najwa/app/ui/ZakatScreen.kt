package org.najwa.app.ui

import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.najwa.app.R
import org.najwa.app.platform.Counts
import org.najwa.app.platform.ZakatStore
import org.najwa.app.platform.hijriLabel
import org.najwa.core.*
import java.time.LocalDate
import java.util.Locale

/** A typed amount: Arabic or Persian digits, either decimal mark, thousands separators ignored. */
internal fun parseAmount(text: String): Double {
    val latin=buildString {
        text.forEach {ch->
            when(ch) {
                in '٠'..'٩' -> append('0'+(ch-'٠'))
                in '۰'..'۹' -> append('0'+(ch-'۰'))
                '٫',',' -> append('.')
                '٬',' ',' ' -> {}
                else -> if(ch.isDigit() || ch=='.') append(ch)
            }
        }
    }
    // Only the last mark is the decimal one: "1.250.000" and "1,250.5" both read right.
    val last=latin.lastIndexOf('.')
    val clean=if(last<0) latin else latin.substring(0,last).replace(".","")+"."+latin.substring(last+1)
    return clean.toDoubleOrNull()?.takeIf {it.isFinite()} ?: 0.0
}

/** An amount with two decimals at most and grouped thousands, in the chosen digits. */
@Composable internal fun money(v: Double,currency: String=""): String {
    val context=LocalContext.current
    val f=java.text.NumberFormat.getNumberInstance(Locale.US).apply {maximumFractionDigits=if(v>=1000) 0 else 2;minimumFractionDigits=0}
    return Counts.digits(context,f.format(v))+if(currency.isBlank()) "" else " "+currency
}

@Composable fun ZakatScreen(p: Preferences,onSave: (Preferences)->Unit,onBack: ()->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    var input by remember {mutableStateOf(ZakatStore.load(context))}
    fun update(next: ZakatInput) {input=next;ZakatStore.save(context,next)}
    val r=remember(input) {Zakat.of(input)}
    BackLink(stringResource(R.string.tools_back),onBack)
    PageHeading(stringResource(R.string.z22_title),stringResource(R.string.z22_intro))

    // What is due, first: it answers the question the person came with.
    val gold=accent("amber")
    Panel(Modifier.fillMaxWidth().padding(bottom=14.dp),radius=26,selected=r.reached) {
        Column(Modifier.padding(20.dp).semantics(mergeDescendants=true) {liveRegion=LiveRegionMode.Polite},verticalArrangement=Arrangement.spacedBy(6.dp)) {
            Text(stringResource(R.string.z22_due),color=c.secondary,fontSize=13.sp)
            when {
                r.nisab==null -> Text(stringResource(R.string.z22_need_price),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,lineHeight=24.sp)
                r.reached -> Text(money(r.due,input.currency),color=c.mint,fontSize=34.sp,fontWeight=FontWeight.Bold)
                else -> Text(stringResource(R.string.z22_below),color=c.text,fontSize=17.sp,fontWeight=FontWeight.Bold,lineHeight=24.sp)
            }
            Row(horizontalArrangement=Arrangement.spacedBy(10.dp),modifier=Modifier.padding(top=6.dp)) {
                Fact(stringResource(R.string.z22_total),money(r.total,input.currency),Modifier.weight(1f))
                Fact(stringResource(R.string.z22_nisab),r.nisab?.let {money(it,input.currency)} ?: "—",Modifier.weight(1f))
            }
            val nisab=r.nisab
            if(nisab!=null && !r.reached && r.total>0)
                Text(stringResource(R.string.z22_left_to_nisab,money(nisab-r.total,input.currency)),color=c.secondary,fontSize=12.sp)
        }
    }

    SettingsCard(stringResource(R.string.z22_prices),stringResource(R.string.z22_prices_help)) {
        AmountField(stringResource(R.string.z22_gold_price),input.goldPrice) {update(input.copy(goldPrice=it))}
        AmountField(stringResource(R.string.z22_silver_price),input.silverPrice) {update(input.copy(silverPrice=it))}
        OutlinedTextField(input.currency,{update(input.copy(currency=it.take(8)))},label={Text(stringResource(R.string.z22_currency))},singleLine=true,
            modifier=Modifier.fillMaxWidth().padding(top=6.dp))
    }
    Spacer(Modifier.height(12.dp))
    SettingsCard(stringResource(R.string.z22_money),stringResource(R.string.z22_money_help)) {
        AmountField(stringResource(R.string.z22_cash),input.cash) {update(input.copy(cash=it))}
        AmountField(stringResource(R.string.z22_trade),input.trade) {update(input.copy(trade=it))}
        AmountField(stringResource(R.string.z22_receivable),input.receivable) {update(input.copy(receivable=it))}
    }
    Spacer(Modifier.height(12.dp))
    SettingsCard(stringResource(R.string.z22_gold),stringResource(R.string.z22_gold_help)) {
        Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            AmountField(stringResource(R.string.z22_karat,24),input.gold24,Modifier.weight(1f)) {update(input.copy(gold24=it))}
            AmountField(stringResource(R.string.z22_karat,22),input.gold22,Modifier.weight(1f)) {update(input.copy(gold22=it))}
        }
        Row(horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            AmountField(stringResource(R.string.z22_karat,21),input.gold21,Modifier.weight(1f)) {update(input.copy(gold21=it))}
            AmountField(stringResource(R.string.z22_karat,18),input.gold18,Modifier.weight(1f)) {update(input.copy(gold18=it))}
        }
        if(r.pureGold>0) Text(stringResource(R.string.z22_pure_gold,money(r.pureGold)),color=gold.ink,fontSize=12.sp,modifier=Modifier.padding(top=4.dp))
        AmountField(stringResource(R.string.z22_silver),input.silver) {update(input.copy(silver=it))}
    }
    Spacer(Modifier.height(12.dp))
    SettingsCard(stringResource(R.string.z22_debts),stringResource(R.string.z22_debts_help)) {
        AmountField(stringResource(R.string.z22_debts_now),input.debts) {update(input.copy(debts=it))}
    }
    Spacer(Modifier.height(12.dp))
    SettingsCard(stringResource(R.string.z22_basis),stringResource(R.string.z22_basis_help)) {
        Row(Modifier.horizontalScroll(rememberScrollState()),horizontalArrangement=Arrangement.spacedBy(8.dp)) {
            listOf(NisabBasis.LOWER to R.string.z22_basis_lower,NisabBasis.GOLD to R.string.z22_basis_gold,NisabBasis.SILVER to R.string.z22_basis_silver).forEach {(b,label)->
                val on=input.basis==b
                Text(stringResource(label),Modifier.clip(RoundedCornerShape(99.dp)).background(if(on) c.mint else c.selected)
                    .clickable(role=Role.RadioButton) {update(input.copy(basis=b))}.semantics {selected=on}.padding(horizontal=14.dp,vertical=9.dp),
                    color=if(on) c.bg else c.text,fontSize=14.sp,fontWeight=if(on) FontWeight.Bold else FontWeight.Normal)
            }
        }
    }
    Spacer(Modifier.height(12.dp))
    HawlCard(p,onSave)
    Spacer(Modifier.height(12.dp))
    if(r.reached) Action(stringResource(R.string.z22_share),Modifier.fillMaxWidth()) {
        val text=listOf(context.getString(R.string.z22_title),
            context.getString(R.string.z22_total)+": "+Counts.digits(context,"%.2f".format(Locale.US,r.total))+" "+input.currency,
            context.getString(R.string.z22_due)+": "+Counts.digits(context,"%.2f".format(Locale.US,r.due))+" "+input.currency).joinToString("\n")
        context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,text),null))
    }
    Text(stringResource(R.string.z22_note),color=c.secondary,fontSize=11.sp,lineHeight=17.sp,textAlign=TextAlign.Center,modifier=Modifier.fillMaxWidth().padding(vertical=14.dp))
}

@Composable private fun Fact(label: String,value: String,modifier: Modifier) {
    val c=LocalPalette.current
    Column(modifier.background(c.selected,RoundedCornerShape(14.dp)).padding(10.dp)) {
        Text(label,color=c.secondary,fontSize=11.sp)
        Text(value,color=c.text,fontSize=15.sp,fontWeight=FontWeight.Bold,maxLines=1)
    }
}

@Composable private fun AmountField(label: String,value: Double,modifier: Modifier=Modifier.fillMaxWidth(),onChange: (Double)->Unit) {
    // The typed text is kept as typed ("12." stays "12."), and only its value goes to the calculation.
    var text by remember {mutableStateOf(if(value==0.0) "" else java.math.BigDecimal(value).stripTrailingZeros().toPlainString())}
    OutlinedTextField(text,{text=it.take(18);onChange(parseAmount(text))},label={Text(label)},singleLine=true,
        keyboardOptions=KeyboardOptions(keyboardType=KeyboardType.Decimal),modifier=modifier.padding(top=6.dp))
}

/** The day the zakat year comes round, a reminder on it each year, and how far it is. */
@Composable private fun HawlCard(p: Preferences,onSave: (Preferences)->Unit) {
    val context=LocalContext.current
    val c=LocalPalette.current
    val today=LocalDate.now(p.city.zoneId)
    val hawl=Zakat.cleanHawl(p.zakatHawl)
    SettingsCard(stringResource(R.string.z22_hawl),stringResource(R.string.z22_hawl_help)) {
        if(hawl==0) {
            Action(stringResource(R.string.z22_hawl_today),Modifier.fillMaxWidth()) {
                val m=hijriMonth(today,p); val d=hijriDay(today,p)
                if(m!=null && d!=null) onSave(p.copy(zakatHawl=m*100+d))
            }
        } else {
            val next=remember(hawl,today,p.hijriOffset) {(1L..400L).map {today.plusDays(it)}.firstOrNull {zakatDue(it,p)}}
            val months=hijriMonthNames()
            Text(stringResource(R.string.z22_hawl_on,Counts.digits(context,(hawl%100).toString()),months.getOrElse(hawl/100-1) {""}),
                color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
            if(next!=null) Text(stringResource(R.string.z22_hawl_next,context.hijriLabel(next,p.hijriOffset),
                Counts.digits(context,java.time.temporal.ChronoUnit.DAYS.between(today,next).toString())),color=c.secondary,fontSize=13.sp)
            // Another day: its month, then the day, one step at a time.
            // The chosen month is brought into view.
            val monthList=androidx.compose.foundation.lazy.rememberLazyListState(initialFirstVisibleItemIndex=(hawl/100-2).coerceAtLeast(0))
            androidx.compose.foundation.lazy.LazyRow(Modifier.padding(top=8.dp),state=monthList,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
                items(months.size) {i-> val name=months[i]
                    val on=hawl/100==i+1
                    Text(name,Modifier.clip(RoundedCornerShape(99.dp)).background(if(on) c.mint else c.selected)
                        .clickable(role=Role.RadioButton) {onSave(p.copy(zakatHawl=(i+1)*100+minOf(hawl%100,30)))}.semantics {selected=on}
                        .padding(horizontal=12.dp,vertical=7.dp),color=if(on) c.bg else c.text,fontSize=13.sp)
                }
            }
            Row(verticalAlignment=Alignment.CenterVertically,modifier=Modifier.padding(top=4.dp)) {
                Text(stringResource(R.string.z22_hawl_day),Modifier.weight(1f),color=c.text,fontSize=14.sp)
                TextButton(onClick={onSave(p.copy(zakatHawl=hawl/100*100+maxOf(hawl%100-1,1)))}) {Text("−",fontSize=20.sp)}
                Text(Counts.digits(context,(hawl%100).toString()),color=c.text,fontSize=16.sp,fontWeight=FontWeight.Bold)
                TextButton(onClick={onSave(p.copy(zakatHawl=hawl/100*100+minOf(hawl%100+1,30)))}) {Text("+",fontSize=20.sp)}
            }
            Row(horizontalArrangement=Arrangement.spacedBy(8.dp),modifier=Modifier.padding(top=6.dp)) {
                TextButton(onClick={
                    val m=hijriMonth(today,p); val d=hijriDay(today,p)
                    if(m!=null && d!=null) onSave(p.copy(zakatHawl=m*100+d))
                }) {Text(stringResource(R.string.z22_hawl_reset))}
                TextButton(onClick={onSave(p.copy(zakatHawl=0))}) {Text(stringResource(R.string.z22_hawl_off),color=c.amber)}
            }
            Text(stringResource(R.string.z22_hawl_reminder),color=c.secondary,fontSize=12.sp)
        }
    }
}

/** The twelve Hijri months, Muharram first. */
@Composable internal fun hijriMonthNames()=listOf(R.string.z22_hm_1,R.string.z22_hm_2,R.string.z22_hm_3,R.string.z22_hm_4,R.string.z22_hm_5,R.string.z22_hm_6,
    R.string.z22_hm_7,R.string.z22_hm_8,R.string.z22_hm_9,R.string.z22_hm_10,R.string.z22_hm_11,R.string.z22_hm_12).map {stringResource(it)}
