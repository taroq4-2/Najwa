package org.najwa.core

import org.junit.Assert.*
import org.junit.Test

class ZakatTest {
    @Test fun karatsBecomePureGold() {
        val i=ZakatInput(gold24=10.0,gold22=24.0,gold21=24.0,gold18=24.0)
        assertEquals(10.0+22+21+18,Zakat.pureGold(i),1e-9)
    }
    @Test fun lowerNisabIsTheSmallerOfTheTwo() {
        val i=ZakatInput(goldPrice=300.0,silverPrice=4.0)
        assertEquals(595*4.0,Zakat.nisab(i)!!,1e-9)
        assertEquals(85*300.0,Zakat.nisab(i.copy(basis=NisabBasis.GOLD))!!,1e-9)
        assertNull(Zakat.nisab(ZakatInput(goldPrice=300.0,basis=NisabBasis.SILVER)))
        assertEquals(85*300.0,Zakat.nisab(ZakatInput(goldPrice=300.0))!!,1e-9)
    }
    @Test fun quarterTenthOnceTheNisabIsReached() {
        val r=Zakat.of(ZakatInput(cash=10_000.0,trade=5_000.0,receivable=1_000.0,debts=2_000.0,goldPrice=300.0,silverPrice=4.0))
        assertEquals(14_000.0,r.total,1e-9)
        assertTrue(r.reached)
        assertEquals(350.0,r.due,1e-9)
    }
    @Test fun belowTheNisabNothingIsDue() {
        val r=Zakat.of(ZakatInput(cash=2_000.0,goldPrice=300.0,silverPrice=4.0))
        assertFalse(r.reached); assertEquals(0.0,r.due,0.0)
        val noPrice=Zakat.of(ZakatInput(cash=1e6))
        assertNull(noPrice.nisab); assertEquals(0.0,noPrice.due,0.0)
    }
    @Test fun goldAndSilverAreValuedAndDebtsNeverGoNegative() {
        val r=Zakat.of(ZakatInput(gold21=96.0,silver=100.0,debts=1e9,goldPrice=300.0,silverPrice=4.0))
        assertEquals(84.0,r.pureGold,1e-9); assertEquals(84*300.0,r.goldValue,1e-9); assertEquals(400.0,r.silverValue,1e-9)
        assertEquals(0.0,r.total,0.0)
    }
    @Test fun nonsenseIsCleaned() {
        val i=ZakatInput(cash=Double.NaN,silver=-5.0,currency="SAR-very-long").sanitized()
        assertEquals(0.0,i.cash,0.0); assertEquals(0.0,i.silver,0.0); assertEquals(8,i.currency.length)
        assertEquals(0,Zakat.cleanHawl(1340)); assertEquals(905,Zakat.cleanHawl(905)); assertEquals(0,Zakat.cleanHawl(1300))
    }
    @Test fun theYearEndIsRemindedOnItsHijriDay() {
        val p=Preferences(zakatHawl=905)
        val days=(0L..400L).map {java.time.LocalDate.of(2026,1,1).plusDays(it)}
        val hits=days.filter {zakatDue(it,p)}
        assertEquals(1,hits.size)
        assertEquals(9,hijriMonth(hits[0],p)); assertEquals(5,hijriDay(hits[0],p))
        assertTrue(days.none {zakatDue(it,Preferences())})
    }
}
