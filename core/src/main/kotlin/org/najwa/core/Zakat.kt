package org.najwa.core

import kotlin.math.max
import kotlin.math.min

/**
 * Zakat on wealth held for a lunar year: cash, gold, silver, trade goods and money owed to you, less debts due now.
 * The nisab is 85 g of pure gold or 595 g of silver; the person enters today's prices, so nothing is fetched.
 * Where scholars differ (which nisab, personal jewellery) the person chooses; the screen says so.
 */
enum class NisabBasis { LOWER, GOLD, SILVER }

data class ZakatInput(
    val cash: Double = 0.0,
    /** Grams of gold by karat: 24, 22, 21, 18. */
    val gold24: Double = 0.0, val gold22: Double = 0.0, val gold21: Double = 0.0, val gold18: Double = 0.0,
    val silver: Double = 0.0,
    val trade: Double = 0.0,
    val receivable: Double = 0.0,
    val debts: Double = 0.0,
    /** Price of one gram of pure (24-karat) gold, and of one gram of silver, in the person's currency. */
    val goldPrice: Double = 0.0, val silverPrice: Double = 0.0,
    val basis: NisabBasis = NisabBasis.LOWER,
    val currency: String = "",
) {
    fun sanitized() = copy(
        cash=clean(cash),gold24=clean(gold24),gold22=clean(gold22),gold21=clean(gold21),gold18=clean(gold18),silver=clean(silver),
        trade=clean(trade),receivable=clean(receivable),debts=clean(debts),goldPrice=clean(goldPrice),silverPrice=clean(silverPrice),
        currency=currency.take(8))
    private fun clean(v: Double) = if(v.isFinite()) min(max(v,0.0),1e13) else 0.0
}

data class ZakatResult(
    val pureGold: Double, val goldValue: Double, val silverValue: Double,
    val total: Double,
    /** Null when the price the chosen nisab needs is missing. */
    val nisab: Double?,
    val due: Double,
    /** A price the answer still waits for: with it, zakat could be due though it does not show yet. */
    val missing: Metal? = null,
) {
    enum class Metal { GOLD, SILVER }
    val reached get() = nisab!=null && total>=nisab && total>0
}

object Zakat {
    const val GOLD_NISAB_GRAMS=85.0
    const val SILVER_NISAB_GRAMS=595.0
    const val RATE=0.025

    fun pureGold(i: ZakatInput) = i.gold24+i.gold22*22/24+i.gold21*21/24+i.gold18*18/24

    /** The single metal this wealth is made of, when it is nothing else. */
    private fun only(i: ZakatInput): ZakatResult.Metal? {
        if(i.cash+i.trade+i.receivable!=0.0) return null
        val gold=pureGold(i)>0;val silver=i.silver>0
        return if(gold==silver) null else if(gold) ZakatResult.Metal.GOLD else ZakatResult.Metal.SILVER
    }
    fun nisab(i: ZakatInput): Double? {
        val gold=i.goldPrice.takeIf {it>0}?.let {it*GOLD_NISAB_GRAMS}
        val silver=i.silverPrice.takeIf {it>0}?.let {it*SILVER_NISAB_GRAMS}
        // Gold alone, or silver alone, is weighed against its own nisab whatever the basis chosen for money.
        when(only(i)) {ZakatResult.Metal.GOLD -> return gold;ZakatResult.Metal.SILVER -> return silver;null -> {}}
        return when(i.basis) {
            NisabBasis.GOLD -> gold
            NisabBasis.SILVER -> silver
            NisabBasis.LOWER -> listOfNotNull(gold,silver).minOrNull()
        }
    }

    /** A Hijri day kept as month*100+day, or 0. */
    fun cleanHawl(day: Int) = day.takeIf {it/100 in 1..12 && it%100 in 1..30} ?: 0

    fun of(input: ZakatInput): ZakatResult {
        val i=input.sanitized()
        val pure=pureGold(i)
        val goldValue=pure*i.goldPrice
        val silverValue=i.silver*i.silverPrice
        val total=max(i.cash+goldValue+silverValue+i.trade+i.receivable-i.debts,0.0)
        val nisab=nisab(i)
        val due=if(nisab!=null && total>=nisab && total>0) total*RATE else 0.0
        // Grams without a price count for nothing, and the lower nisab is not known from one price alone.
        val missing=when {
            pure>0 && i.goldPrice==0.0 -> ZakatResult.Metal.GOLD
            i.silver>0 && i.silverPrice==0.0 -> ZakatResult.Metal.SILVER
            due==0.0 && total>0 && i.basis==NisabBasis.LOWER && only(i)==null -> if(i.silverPrice==0.0) ZakatResult.Metal.SILVER else if(i.goldPrice==0.0) ZakatResult.Metal.GOLD else null
            nisab==null && total>0 -> if(i.basis==NisabBasis.SILVER) ZakatResult.Metal.SILVER else ZakatResult.Metal.GOLD
            else -> null
        }
        return ZakatResult(pure,goldValue,silverValue,total,nisab,due,missing)
    }
}
