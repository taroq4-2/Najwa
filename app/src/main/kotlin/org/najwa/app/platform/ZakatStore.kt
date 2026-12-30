package org.najwa.app.platform

import android.content.Context
import org.json.JSONObject
import org.najwa.core.NisabBasis
import org.najwa.core.ZakatInput

/** What was entered in the zakat calculator, kept on this phone only. */
object ZakatStore {
    const val FILE="najwa_zakat"
    val KARATS=listOf(24,22,21,18)
    private fun prefs(context: Context)=context.getSharedPreferences(FILE,Context.MODE_PRIVATE)
    /** The karat shown among the essentials; 21 unless chosen. */
    fun karat(context: Context)=prefs(context).getInt("karat",21).takeIf {it in KARATS} ?: 21
    fun setKarat(context: Context,k: Int)=prefs(context).edit().putInt("karat",k).apply()
    /** The gold price known for the person's own karat, rather than for pure gold. */
    fun ownPrice(context: Context)=prefs(context).getBoolean("ownPrice",false)
    fun setOwnPrice(context: Context,on: Boolean)=prefs(context).edit().putBoolean("ownPrice",on).apply()

    /** What was given, as the person recorded it. Kept on this phone. */
    data class Paid(val at: Long,val amount: Double,val currency: String)
    fun paid(context: Context): List<Paid> = runCatching {
        val a=org.json.JSONArray(prefs(context).getString("paid",null) ?: "[]")
        (0 until a.length()).mapNotNull {i->runCatching {a.getJSONObject(i).let {Paid(it.getLong("at"),it.getDouble("amount"),it.optString("currency").take(8))}}.getOrNull()}.filter {it.amount.isFinite() && it.amount>0}
    }.getOrDefault(emptyList())
    fun setPaid(context: Context,list: List<Paid>) {
        val a=org.json.JSONArray();list.takeLast(200).forEach {a.put(JSONObject().put("at",it.at).put("amount",it.amount).put("currency",it.currency))}
        prefs(context).edit().putString("paid",a.toString()).apply()
    }
    private const val KEY="input"
    fun load(context: Context): ZakatInput {
        val raw=context.getSharedPreferences(FILE,Context.MODE_PRIVATE).getString(KEY,null) ?: return ZakatInput()
        return runCatching {fromJson(JSONObject(raw))}.getOrDefault(ZakatInput())
    }
    fun save(context: Context,i: ZakatInput) {
        context.getSharedPreferences(FILE,Context.MODE_PRIVATE).edit().putString(KEY,toJson(i.sanitized()).toString()).apply()
    }
    fun toJson(i: ZakatInput)=JSONObject().put("cash",i.cash).put("gold24",i.gold24).put("gold22",i.gold22).put("gold21",i.gold21).put("gold18",i.gold18)
        .put("silver",i.silver).put("trade",i.trade).put("receivable",i.receivable).put("debts",i.debts)
        .put("goldPrice",i.goldPrice).put("silverPrice",i.silverPrice).put("basis",i.basis.name).put("currency",i.currency)
    fun fromJson(j: JSONObject)=ZakatInput(
        cash=j.optDouble("cash",0.0),gold24=j.optDouble("gold24",0.0),gold22=j.optDouble("gold22",0.0),gold21=j.optDouble("gold21",0.0),gold18=j.optDouble("gold18",0.0),
        silver=j.optDouble("silver",0.0),trade=j.optDouble("trade",0.0),receivable=j.optDouble("receivable",0.0),debts=j.optDouble("debts",0.0),
        goldPrice=j.optDouble("goldPrice",0.0),silverPrice=j.optDouble("silverPrice",0.0),
        basis=runCatching {NisabBasis.valueOf(j.optString("basis"))}.getOrDefault(NisabBasis.LOWER),currency=j.optString("currency","")).sanitized()
}
