package org.najwa.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.text.Collator
import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.najwa.app.R
import org.najwa.app.platform.CatalogCountry
import org.najwa.app.platform.CityCatalog
import org.najwa.app.platform.CityNames
import org.najwa.core.*

private enum class CityStep {LIST,COUNTRY,OWN}

/** Where the person prays: found by the phone, looked for in the whole world, or written by hand. */
@Composable fun CityPage(title: String,current: City,p: Preferences,onDismiss: ()->Unit,recent: List<City> = emptyList(),onSelect: (City)->Unit) {
    var step by rememberSaveable {mutableStateOf(CityStep.LIST)}
    val context=LocalContext.current
    val countries=remember(context) {CityCatalog.countries(context)}
    var code by rememberSaveable {mutableStateOf(CityCatalog.forCity(context,current,countries).code)}
    val focus=LocalFocusManager.current
    OverPage(when(step) {CityStep.LIST->title;CityStep.COUNTRY->stringResource(R.string.city_choose_country);CityStep.OWN->stringResource(R.string.city_own_23)},
        {focus.clearFocus();if(step==CityStep.LIST)onDismiss() else step=CityStep.LIST}) {
        when(step) {
            CityStep.LIST->Cities(current,p,countries,countries.first {it.code==code},recent,onSelect,{step=CityStep.COUNTRY},{step=CityStep.OWN})
            CityStep.COUNTRY->Countries(countries,code) {code=it;step=CityStep.LIST}
            CityStep.OWN->OwnPlace(current,onSelect)
        }
    }
}

@Composable private fun countryName(choice: CatalogCountry): String {
    val locale=LocalConfiguration.current.locales[0]
    return nameIn(choice,locale)
}
private fun nameIn(choice: CatalogCountry,locale: Locale)=choice.arabicName?.takeIf {locale.language=="ar"} ?: Locale.Builder().setRegion(choice.code).build().getDisplayCountry(locale)

/** A field to look something up with: round, with its glass, and a way to empty it. */
@Composable internal fun SearchField(value: String,hint: String,modifier: Modifier=Modifier,onChange: (String)->Unit) {
    val c=LocalPalette.current;val focus=LocalFocusManager.current
    OutlinedTextField(value,{onChange(it.take(80))},modifier.fillMaxWidth(),placeholder={Text(hint,fontSize=15.sp)},singleLine=true,shape=CircleShape,
        leadingIcon={Glyph("search",c.secondary,Modifier.size(20.dp))},
        trailingIcon=if(value.isEmpty()) null else ({val clear=stringResource(R.string.search_clear_23);IconButton({onChange("")},Modifier.semantics {contentDescription=clear}) {Glyph("close",c.secondary,Modifier.size(16.dp))}}),
        keyboardOptions=KeyboardOptions(imeAction=ImeAction.Search),keyboardActions=KeyboardActions(onSearch={focus.clearFocus()}),
        colors=OutlinedTextFieldDefaults.colors(focusedContainerColor=c.surface,unfocusedContainerColor=c.surface,focusedBorderColor=c.green,unfocusedBorderColor=c.border))
}

@Composable private fun Cities(current: City,p: Preferences,countries: List<CatalogCountry>,country: CatalogCountry,recent: List<City>,onSelect: (City)->Unit,onCountry: ()->Unit,onOwn: ()->Unit) {
    val context=LocalContext.current;val c=LocalPalette.current
    var query by rememberSaveable {mutableStateOf("")}
    var wrong by remember {mutableStateOf<Int?>(null)}
    val term=citySearchKey(query)
    val here by key(country.code) {
        produceState<Pair<String,Result<List<CityCatalog.Place>>>?>(null,term) {
            if(term.isNotEmpty())delay(180)
            value=term to look {CityCatalog.search(context,country,term)}
        }
    }
    // The other countries are looked through once the person has stopped writing.
    val beyond by produceState<Pair<String,List<CityCatalog.Found>>?>(null,term,country.code) {
        if(term.length<3)return@produceState
        delay(450)
        value=term to look {CityCatalog.elsewhere(context,term,country.code,countries)}.getOrDefault(emptyList())
    }
    val (locating,locate)=rememberCityLocator(onCity={wrong=null;onSelect(it)},onError={wrong=it})
    val arabic=remember(context) {CityNames.arabicRead(context)}
    val found=here?.takeIf {it.first==term}?.second;val places=found?.getOrNull()
    val far=beyond?.takeIf {it.first==term}?.second
    fun choose(of: CatalogCountry,place: CityCatalog.Place) {
        val city=runCatching {place.city(of,if(arabic) CityNames.written(place.name,place.names,query) else place.name)}.getOrNull()
        if(city==null)wrong=R.string.city_unavailable_zone else onSelect(city)
    }
    fun chosen(of: CatalogCountry,place: CityCatalog.Place)=if(current.catalogId!=null) current.catalogId==place.id && current.countryCode==of.code else place.name==current.name && place.zone==current.zone
    val state=rememberLazyListState()
    LaunchedEffect(term) {state.scrollToItem(0)}
    SearchField(query,stringResource(R.string.city_find_23),Modifier.padding(start=16.dp,end=16.dp,top=6.dp,bottom=12.dp)) {query=it;wrong=null}
    LazyColumn(Modifier.fillMaxSize(),state,contentPadding=PaddingValues(start=16.dp,end=16.dp,bottom=overBottom())) {
        wrong?.let {w->item("wrong") {Box(Modifier.padding(bottom=12.dp)) {NoteRow(stringResource(w))}}}
        if(term.isEmpty()) {
            item("now") {CityNow(current,p)}
            item("ways") {
                Column(Modifier.padding(bottom=8.dp)) {
                    ListRow(0,2,onClick={if(!locating) {wrong=null;locate()}}) {
                        RowSign("target");RowWords(stringResource(if(locating) R.string.qibla_locating else R.string.locate_my_location),stringResource(R.string.city_here_line_23))
                        if(locating)CircularProgressIndicator(Modifier.size(22.dp),color=c.mint,strokeWidth=2.5.dp)
                    }
                    ListRow(1,2,onClick=onOwn) {RowSign("pin");RowWords(stringResource(R.string.city_own_23),stringResource(R.string.city_own_line_23))}
                }
            }
            val last=recent.filter {it!=current}
            if(last.isNotEmpty())item("recent") {
                Column(Modifier.padding(bottom=6.dp)) {
                    ListTitle(stringResource(R.string.city_recent_23))
                    LazyRow(horizontalArrangement=Arrangement.spacedBy(8.dp)) {items(last) {city->Pill(city.shown(),{onSelect(city)},glyph="restore")}}
                }
            }
            item("country") {ListTitle(stringResource(R.string.city_in_23,countryName(country)),action=stringResource(R.string.city_other_country_23),onAction=onCountry)}
        } else if(!places.isNullOrEmpty())item("country") {ListTitle(stringResource(R.string.city_in_23,countryName(country)))}
        when {
            found?.isFailure==true->item("failed") {NoteRow(uiText("تعذّر تحميل قائمة المدن. يمكنك إدخال موقع مخصص."))}
            places==null->item("busy") {Busy(stringResource(R.string.city_busy_23))}
            else->places(places,"h",{country},arabic,query,{chosen(country,it)},null) {choose(country,it)}
        }
        if(term.length>=3)when {
            far==null->if(places!=null)item("looking") {Busy(stringResource(R.string.city_world_busy_23))}
            far.isNotEmpty()-> {
                item("beyond") {ListTitle(stringResource(R.string.city_elsewhere_23),Modifier.padding(top=8.dp))}
                val of=far.associate {it.place to it.country}
                places(far.map {it.place},"w",of::getValue,arabic,query,{chosen(of.getValue(it),it)},p) {choose(of.getValue(it),it)}
            }
        }
        if(term.isNotEmpty() && places?.isEmpty()==true && (term.length<3 || far?.isEmpty()==true))item("none") {
            EmptyNote("search",stringResource(R.string.city_none_23))
            ListRow(0,1,onClick=onOwn) {RowSign("pin");RowWords(stringResource(R.string.city_own_23),stringResource(R.string.city_own_line_23))}
        }
        if(places?.size==100)item("more") {Text(stringResource(R.string.city_search_limit),Modifier.padding(horizontal=8.dp,vertical=12.dp),color=c.secondary,fontSize=13.sp,lineHeight=20.sp)}
    }
}
private suspend fun <T> look(read: suspend ()->T): Result<T> = withContext(Dispatchers.IO) {
    try {Result.success(read())} catch(e: CancellationException) {throw e} catch(e: Exception) {Result.failure(e)}
}
/** [clock]: given for places far away, to write what the time is there now. */
private fun LazyListScope.places(list: List<CityCatalog.Place>,part: String,of: (CityCatalog.Place)->CatalogCountry,arabic: Boolean,term: String,chosen: (CityCatalog.Place)->Boolean,clock: Preferences?,onChoose: (CityCatalog.Place)->Unit) {
    itemsIndexed(list,key={_,it->part+of(it).code+it.id}) {i,place->
        val c=LocalPalette.current;val on=chosen(place);val own=arabic || place.latin==null
        val name=if(arabic) CityNames.written(place.name,place.names,term) else if(own) place.name else place.latin.orEmpty()
        // A region written only in Arabic is of no help beside a Latin name.
        val region=place.region.takeIf {(own || it.none {x->x in '\u0600'..'\u06FF'}) && it!=name}.orEmpty().trim('\u200e','\u200f',' ')
        val line=if(clock!=null) listOf(countryName(of(place)),region).filter {it.isNotEmpty()}.joinToString("، ".takeIf {arabic} ?: ", ") else region
        ListRow(i,list.size,chosen=on,minHeight=60.dp,onClick={onChoose(place)}) {
            RowWords(name,line,most=1)
            if(on)Glyph("check",c.mint,Modifier.size(22.dp))
            else if(clock!=null)remember(place) {runCatching {place.city(of(place))}.getOrNull()}?.let {Text(localizedUiTime(Instant.now(),clock.copy(city=it)),color=c.secondary,fontSize=13.sp)}
        }
    }
}
@Composable private fun Busy(text: String) {
    val c=LocalPalette.current
    Row(Modifier.fillMaxWidth().padding(16.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(12.dp,Alignment.CenterHorizontally)) {
        CircularProgressIndicator(Modifier.size(20.dp),color=c.mint,strokeWidth=2.5.dp);Text(text,color=c.secondary,fontSize=14.sp)
    }
}
/** The city the times are for now, with the hour there. */
@Composable internal fun CityNow(city: City,p: Preferences,modifier: Modifier=Modifier,label: String=stringResource(R.string.city_now_23)) {
    val c=LocalPalette.current;val context=LocalContext.current
    val here=p.copy(city=city)
    val next=remember(city,p.method,p.hanafi) {runCatching {val now=Instant.now();val day=now.atZone(city.zoneId).toLocalDate();(0L..1L).flatMap {PrayerCalculator().calculate(day.plusDays(it),here).prayers}.firstOrNull {it.time>now}}.getOrNull()}
    val country=remember(city) {CityCatalog.countries(context).firstOrNull {it.code==(city.countryCode ?: CityCatalog.forZone(city.zone))}}
    Box(modifier.fillMaxWidth().padding(bottom=14.dp).clip(RoundedCornerShape(30.dp)).background(Brush.linearGradient(listOf(c.accent.nightStart,c.accent.light)))) {
        // Drawn behind, so that the card is as tall as its words and no taller.
        Box(Modifier.matchParentSize()) {Box(Modifier.align(Alignment.CenterEnd).offset(44.dp).requiredSize(170.dp).background(Color.White.copy(alpha=.07f),PetalShape(10,.07f)))}
        Row(Modifier.padding(20.dp),verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(16.dp)) {
            Box(Modifier.size(54.dp).background(Color.White.copy(alpha=.16f),Petals),contentAlignment=Alignment.Center) {Glyph("pin",Color.White,Modifier.size(27.dp))}
            Column(Modifier.weight(1f)) {
                Text(label,color=Color.White.copy(alpha=.85f),fontSize=13.sp)
                Text(city.shown(),color=Color.White,fontSize=25.sp,lineHeight=34.sp,fontWeight=FontWeight.Bold)
                Text(listOfNotNull(country?.let {countryName(it)},stringResource(R.string.city_clock_23,localizedUiTime(Instant.now(),here))).joinToString(" · "),color=Color.White.copy(alpha=.85f),fontSize=14.sp,lineHeight=21.sp)
                // The next prayer there: a wrong city is seen at once, before anything depends on it.
                next?.let {Text(localizedPrayerName(it.prayer)+" "+localizedUiTime(it.time,here),Modifier.padding(top=10.dp).background(Color.White.copy(alpha=.16f),CircleShape).padding(horizontal=14.dp,vertical=6.dp),color=Color.White,fontSize=16.sp,fontWeight=FontWeight.Bold)}
            }
        }
    }
}

@Composable private fun Countries(countries: List<CatalogCountry>,code: String,onSelect: (String)->Unit) {
    val c=LocalPalette.current;val locale=LocalConfiguration.current.locales[0]
    var query by rememberSaveable {mutableStateOf("")}
    val names=remember(countries,locale) {
        val collator=Collator.getInstance(locale)
        countries.map {it to nameIn(it,locale)}.sortedWith {a,b->collator.compare(a.second,b.second)}
    }
    val term=citySearchKey(query)
    val shown=remember(names,term) {if(term.isEmpty()) names else names.filter {(choice,name)->term in citySearchKey(name) || term==citySearchKey(choice.code) || term in citySearchKey(nameIn(choice,Locale.ENGLISH).ifEmpty {choice.code})}}
    val state=rememberLazyListState()
    // Opens where the chosen country is.
    LaunchedEffect(term) {state.scrollToItem(if(term.isEmpty()) (shown.indexOfFirst {it.first.code==code}-2).coerceAtLeast(0) else 0)}
    SearchField(query,stringResource(R.string.city_search_country),Modifier.padding(start=16.dp,end=16.dp,top=6.dp,bottom=12.dp)) {query=it}
    LazyColumn(Modifier.fillMaxSize(),state,contentPadding=PaddingValues(start=16.dp,end=16.dp,bottom=overBottom())) {
        itemsIndexed(shown,key={_,it->it.first.code}) {i,(choice,name)->
            ListRow(i,shown.size,chosen=choice.code==code,minHeight=56.dp,onClick={onSelect(choice.code)}) {RowWords(name);if(choice.code==code)Glyph("check",c.mint,Modifier.size(22.dp))}
        }
        if(shown.isEmpty())item {EmptyNote("search",stringResource(R.string.city_none_23))}
    }
}

/** A place written by hand: its name, where it is, and the clock it goes by. */
@Composable private fun OwnPlace(current: City,onSelect: (City)->Unit) {
    val c=LocalPalette.current
    // The one written before is there to be corrected; otherwise the fields wait, empty, and the clock is the phone's city's.
    val own=current.catalogId==null && current!=Preferences().city;val shownName=if(own) current.name else ""
    var name by rememberSaveable {mutableStateOf(shownName)}
    var lat by rememberSaveable {mutableStateOf(if(own) current.latitude.toString() else "")}
    var lon by rememberSaveable {mutableStateOf(if(own) current.longitude.toString() else "")}
    var zone by rememberSaveable {mutableStateOf(current.zone)}
    var tried by rememberSaveable {mutableStateOf(false)}
    val zones=remember {ZoneId.getAvailableZoneIds().filter {'/' in it && !it.startsWith("Etc") && !it.startsWith("System")}.sorted()}
    fun number(text: String,limit: Double)=runCatching {normalizedNumber(text).toDouble()}.getOrNull()?.takeIf {it.isFinite() && it in -limit..limit}
    val x=number(lat,90.0);val y=number(lon,180.0);val known=runCatching {ZoneId.of(zone.trim())}.isSuccess
    val like=remember(zone) {if(known) emptyList() else zones.filter {zone.trim().replace(' ','_').lowercase() in it.lowercase()}.take(6)}
    val decimal=KeyboardOptions(keyboardType=KeyboardType.Decimal,imeAction=ImeAction.Next)
    val shape=RoundedCornerShape(18.dp);val latin=LocalTextStyle.current.copy(textDirection=androidx.compose.ui.text.style.TextDirection.Ltr,textAlign=androidx.compose.ui.text.style.TextAlign.Start)
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal=16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.city_own_help_23),Modifier.padding(horizontal=4.dp,vertical=4.dp),color=c.secondary,fontSize=14.sp,lineHeight=22.sp)
        OutlinedTextField(name,{name=it.take(60)},Modifier.fillMaxWidth(),label={Text(uiText("اسم الموقع"))},singleLine=true,shape=shape,isError=tried && name.isBlank(),keyboardOptions=KeyboardOptions(imeAction=ImeAction.Next))
        OutlinedTextField(lat,{lat=it.take(20)},Modifier.fillMaxWidth(),label={Text(uiText("خط العرض · −90 إلى 90"))},singleLine=true,shape=shape,isError=x==null && (tried || lat.isNotEmpty()),textStyle=latin,keyboardOptions=decimal)
        OutlinedTextField(lon,{lon=it.take(20)},Modifier.fillMaxWidth(),label={Text(uiText("خط الطول · −180 إلى 180"))},singleLine=true,shape=shape,isError=y==null && (tried || lon.isNotEmpty()),textStyle=latin,keyboardOptions=decimal)
        OutlinedTextField(zone,{zone=it.take(60)},Modifier.fillMaxWidth(),label={Text(uiText("المنطقة الزمنية"))},supportingText={Text(uiText("مثال: Asia/Riyadh"))},singleLine=true,shape=shape,textStyle=latin,isError=!known,keyboardOptions=KeyboardOptions(imeAction=ImeAction.Done))
        if(like.isNotEmpty())Column {like.forEachIndexed {i,z->ListRow(i,like.size,minHeight=48.dp,onClick={zone=z}) {RowWords(z)}}}
        if(tried && (name.isBlank() || x==null || y==null || !known))NoteRow(uiText("تحقق من الاسم والإحداثيات والمنطقة الزمنية."))
        MainButton(uiText("حفظ الموقع"),"check") {
            tried=true
            if(name.isNotBlank() && x!=null && y!=null && known)runCatching {City(name.trim(),x,y,zone.trim())}.onSuccess(onSelect)
        }
        Spacer(Modifier.height(overBottom()))
    }
}
