/*
计量经济学期末项目  提交用完整复现代码
研究题目：工作日与非工作日的共享单车小时需求差异

所选课程 CSV：bike_regression.csv
软件要求：Stata 16 或以上；全部使用内置命令，无须安装扩展包。
唯一数据输入：上述课程 CSV；不读取已有回归结果或其他分析脚本。

运行顺序：
  1. 将本 do-file 与 bike_regression.csv 放在同一目录。
  2. 将 Stata 当前工作目录切换到该目录。
  3. 一次运行：do "final_project_submission.do"
  也可传入数据所在目录：
     do "完整路径/final_project_submission.do" "CSV 所在目录的完整路径"

本文件依次执行：数据核查、描述统计、M1--M4 回归及检验、
小时条件差异、时间留出评估、表1--表5整理、图1--图2绘制。
输出全部写入当前目录下的 stata_submission_results/，不修改课程 CSV。
其中 tables/ 包含论文五张表的数值，figures/ 包含两张图及绘图数据。
图形复现相同的样本、统计量与95%置信区间，排版由 Stata 绘图命令实现。
*/

version 16.0
clear all
set more off
set linesize 160
set graphics off
args root
if `"`root'"' != "" cd `"`root'"'

local csv "bike_regression.csv"
local out "stata_submission_results"
capture confirm file "`csv'"
if _rc {
    display as error "未找到课程 CSV：`csv'。请切换工作目录，或将数据目录作为参数传入。"
    exit 601
}
capture mkdir "`out'"
capture mkdir "`out'/tables"
capture mkdir "`out'/figures"
capture log close final_project_submission
log using "`out'/reproduction.log", name(final_project_submission) text replace
display "INPUT_CSV: `csv'"

* -----------------------------------------------------------------------------
* 第2部分  数据、变量与样本检查
* asdouble 保留数值精度；日期与小时共同构成观测键。
* -----------------------------------------------------------------------------
import delimited using "`csv'", clear varnames(1) encoding(utf8) asdouble
isid date_id hour
assert _N == 17379
foreach v of varlist _all {
    assert !missing(`v')
}
assert inrange(hour,0,23) & hour==floor(hour)
assert inrange(month,1,12) & inlist(year,2011,2012)
assert inrange(weekday,0,6) & inlist(holiday,0,1)
assert inrange(weather_raw,1,4)
assert weather == cond(inlist(weather_raw,3,4),3,weather_raw)
assert rental_count > 0
assert abs(ln_rentals-ln(rental_count)) < 1e-8
assert abs(temp_norm_sq-temp_norm^2) < 1e-8
assert inrange(humidity_pct,0,100)

gen double day = daily(date,"YMD")
format day %td
assert !missing(day)
assert date_id == day-td(01jan2011)+1
assert year == year(day) & month == month(day) & weekday == dow(day)
assert workingday == (!inlist(weekday,0,6) & holiday==0)
bysort date_id: gen int hours_in_day = _N
assert complete_day == (hours_in_day==24)
gen int week_block = floor((date_id-1)/7)+1
sort date_id hour

label variable rental_count "小时租借量（次）"
label variable ln_rentals "小时租借量自然对数"
label variable temp_norm "标准化温度"
label variable temp_norm_sq "标准化温度平方"
label variable humidity_pct "湿度（百分点）"
label variable wind_norm "标准化风速"

preserve
    bysort date_id: keep if _n==1
    sort day
    assert _N==731
    assert day==td(01jan2011)+_n-1
    quietly count if hours_in_day==24
    assert r(N)==655
    gen int absent_hour_slots=24-hours_in_day
    quietly summarize absent_hour_slots, meanonly
    assert r(sum)==165
    keep date_id date day hours_in_day complete_day absent_hour_slots
    export delimited using "`out'/daily_coverage.csv", replace
restore

* 表1：全样本描述性统计；标准差为样本标准差。
tempname pd
postfile `pd' str32 variable str100 variable_label double N double mean double sd double min double max using "`out'/descriptive.dta", replace
foreach v in rental_count ln_rentals temp_norm humidity_pct wind_norm {
    quietly summarize `v'
    local label : variable label `v'
    post `pd' ("`v'") ("`label'") (r(N)) (r(mean)) (r(sd)) (r(min)) (r(max))
}
postclose `pd'
preserve
    use "`out'/descriptive.dta", clear
    export delimited using "`out'/tables/table1_descriptive.csv", replace
    format mean sd min max %12.4f
    list variable_label N mean sd min max, noobs abbreviate(24)
restore

* 图1的数据：按工作日类型与小时计算观测租借量的算术平均值。
preserve
    collapse (mean) mean_rentals=rental_count (count) observations=rental_count, by(workingday hour)
    sort workingday hour
    assert _N==48
    export delimited using "`out'/figures/figure1_data.csv", replace
restore

* -----------------------------------------------------------------------------
* 第3--5部分  模型、回归结果和稳健性比较
* M1：共同小时曲线；M2：加入小时与工作日交互项。
* M3：M2方程，只保留完整24小时日；M4：M2方程，改用七日块聚类。
* 基准组：0时、非工作日、晴或少云、1月、2011年。
* -----------------------------------------------------------------------------
local common "c.temp_norm##c.temp_norm c.humidity_pct c.wind_norm ib1.weather ib1.month ib2011.year"
tempname pe pm pt pf
postfile `pe' str12 model str70 term double b double se double p double lo double hi double N double r2 double df double clusters using "`out'/estimates.dta", replace
postfile `pm' str12 model double N double k double r2 double r2_a double rmse double clusters using "`out'/models.dta", replace
postfile `pt' str40 test_name double F double df double df_r double p using "`out'/tests.dta", replace
postfile `pf' str12 model str40 contrast double b double se double p double lo double hi double pct double pct_lo double pct_hi using "`out'/effects.dta", replace

foreach m in M1 M2 M3 M4 {
    local subset ""
    local clust date_id
    local time "ib0.hour ib0.workingday"
    if "`m'"!="M1" local time "ib0.hour##ib0.workingday"
    if "`m'"=="M3" local subset "if complete_day==1"
    if "`m'"=="M4" local clust week_block

    regress ln_rentals `time' `common' `subset', vce(cluster `clust')
    estimates store `m'
    post `pm' ("`m'") (e(N)) (e(rank)) (e(r2)) (e(r2_a)) (e(rmse)) (e(N_clust))

    matrix bb=e(b)
    matrix vv=e(V)
    local terms : colnames bb
    local j=0
    foreach term of local terms {
        local ++j
        scalar b0=bb[1,`j']
        scalar s0=sqrt(vv[`j',`j'])
        scalar p0=cond(s0>0,2*ttail(e(df_r),abs(b0/s0)),.)
        scalar c0=invttail(e(df_r),.025)
        post `pe' ("`m'") ("`term'") (b0) (s0) (p0) (b0-c0*s0) (b0+c0*s0) (e(N)) (e(r2)) (e(df_r)) (e(N_clust))
    }

    if "`m'"=="M2" {
        testparm i.hour#i.workingday
        post `pt' ("hour_workday_interactions") (r(F)) (r(df)) (r(df_r)) (r(p))
    }

    * 第h小时工作日总差异=工作日主效应+该小时交互项。
    * lincom 同时利用二者方差和协方差计算标准误。
    foreach h of numlist 0/23 {
        local expr "1.workingday"
        if "`m'"!="M1" & `h'>0 local expr "1.workingday + `h'.hour#1.workingday"
        quietly lincom `expr'
        post `pf' ("`m'") ("workday_hour_`h'") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (100*(exp(r(estimate))-1)) (100*(exp(r(lb))-1)) (100*(exp(r(ub))-1))
    }
    foreach w in 2 3 {
        quietly lincom `w'.weather
        post `pf' ("`m'") ("weather_`w'") (r(estimate)) (r(se)) (r(p)) (r(lb)) (r(ub)) (100*(exp(r(estimate))-1)) (100*(exp(r(lb))-1)) (100*(exp(r(ub))-1))
    }
}
postclose `pe'
postclose `pm'
postclose `pt'
postclose `pf'

* 在日志中并列显示模型；完整系数与标准误也会导出CSV。
estimates table M1 M2 M3 M4, b(%10.4f) se(%10.4f) stats(N r2)

* -----------------------------------------------------------------------------
* 第6部分  时间留出评估
* 训练期：2011-01-01至2012-09-30；测试期：2012-10-01至2012-12-31。
* 仅在训练期拟合参数和残差重转换因子，测试使用当期实际天气。
* -----------------------------------------------------------------------------
gen byte train=day<td(01oct2012)
quietly count if train
assert r(N)==15211
quietly count if !train
assert r(N)==2168
gen double prediction_base=.
gen double prediction_interaction=.
tempname pv
postfile `pv' str20 model double train_N double test_N double smear double mae double rmse double wape using "`out'/validation.dta", replace

foreach kind in base interaction {
    local time "ib0.hour ib0.workingday"
    if "`kind'"=="interaction" local time "ib0.hour##ib0.workingday"
    quietly regress ln_rentals `time' `common' if train, vce(cluster date_id)
    local ntrain=e(N)
    predict double xb_`kind', xb
    predict double resid_`kind' if train, resid
    gen double eresid_`kind'=exp(resid_`kind') if train
    quietly summarize eresid_`kind' if train, meanonly
    local smear=r(mean)
    replace prediction_`kind'=exp(xb_`kind')*`smear' if !train
    gen double ae_`kind'=abs(rental_count-prediction_`kind') if !train
    gen double se_`kind'=(rental_count-prediction_`kind')^2 if !train
    quietly summarize ae_`kind' if !train, meanonly
    local mae=r(mean)
    local ntest=r(N)
    quietly summarize se_`kind' if !train, meanonly
    local rmse=sqrt(r(mean))
    quietly summarize rental_count if !train, meanonly
    local wape=`mae'/r(mean)
    post `pv' ("`kind'") (`ntrain') (`ntest') (`smear') (`mae') (`rmse') (`wape')
}

* 简单基准：每个工作日类型和小时组合的训练期历史均值。
bysort workingday hour: egen double prediction_seasonal=mean(cond(train,rental_count,.))
gen double ae_seasonal=abs(rental_count-prediction_seasonal) if !train
gen double se_seasonal=(rental_count-prediction_seasonal)^2 if !train
quietly count if train
local ntrain=r(N)
quietly summarize ae_seasonal if !train, meanonly
local mae=r(mean)
local ntest=r(N)
quietly summarize se_seasonal if !train, meanonly
local rmse=sqrt(r(mean))
quietly summarize rental_count if !train, meanonly
local wape=`mae'/r(mean)
post `pv' ("seasonal") (`ntrain') (`ntest') (.) (`mae') (`rmse') (`wape')
postclose `pv'
preserve
    keep date_id date hour workingday rental_count train prediction_base prediction_interaction prediction_seasonal
    sort date_id hour
    export delimited using "`out'/predictions.csv", replace
restore

* -----------------------------------------------------------------------------
* 整理论文表2--表5及完整回归输出
* CSV保留精度，论文中的小数位来自对这些数值的显示舍入。
* -----------------------------------------------------------------------------
foreach dataset in estimates models tests effects validation {
    preserve
        use "`out'/`dataset'.dta", clear
        export delimited using "`out'/`dataset'.csv", replace
    restore
}

* 表2：主回归系数和标准误。N、R方与聚类数在 models.csv 中。
preserve
    use "`out'/estimates.dta", clear
    keep if inlist(model,"M1","M2","M3")
    keep if inlist(term,"2.weather","3.weather","temp_norm","c.temp_norm#c.temp_norm","humidity_pct","wind_norm")
    keep model term b se
    reshape wide b se, i(term) j(model) string
    gen byte row_order=.
    gen str100 variable_label=""
    local j=0
    foreach term in 2.weather 3.weather temp_norm c.temp_norm#c.temp_norm humidity_pct wind_norm {
        local ++j
        replace row_order=`j' if term=="`term'"
    }
    replace variable_label="雾或多云" if term=="2.weather"
    replace variable_label="雨雪天气" if term=="3.weather"
    replace variable_label="标准化温度" if term=="temp_norm"
    replace variable_label="标准化温度平方" if term=="c.temp_norm#c.temp_norm"
    replace variable_label="湿度（每百分点）" if term=="humidity_pct"
    replace variable_label="标准化风速" if term=="wind_norm"
    sort row_order
    keep variable_label term bM1 seM1 bM2 seM2 bM3 seM3
    order variable_label term bM1 seM1 bM2 seM2 bM3 seM3
    export delimited using "`out'/tables/table2_regressions.csv", replace
restore

* 表3：M2核心条件差异。pct为条件几何均值差异的百分比。
preserve
    use "`out'/effects.dta", clear
    keep if model=="M2"
    gen byte row_order=.
    gen str100 comparison=""
    local j=0
    foreach key in workday_hour_8 workday_hour_13 workday_hour_17 workday_hour_18 weather_2 weather_3 {
        local ++j
        replace row_order=`j' if contrast=="`key'"
    }
    keep if !missing(row_order)
    replace comparison="工作日8时" if contrast=="workday_hour_8"
    replace comparison="工作日13时" if contrast=="workday_hour_13"
    replace comparison="工作日17时" if contrast=="workday_hour_17"
    replace comparison="工作日18时" if contrast=="workday_hour_18"
    replace comparison="雾或多云" if contrast=="weather_2"
    replace comparison="雨雪天气" if contrast=="weather_3"
    sort row_order
    keep comparison contrast b se p lo hi pct pct_lo pct_hi
    order comparison contrast b se p lo hi pct pct_lo pct_hi
    export delimited using "`out'/tables/table3_effects.csv", replace
restore

* 表4：相同的核心差异在M2、M3、M4下的点估计及95%区间。
preserve
    use "`out'/effects.dta", clear
    keep if inlist(model,"M2","M3","M4")
    keep if inlist(contrast,"workday_hour_8","workday_hour_13","workday_hour_17","weather_3")
    keep model contrast pct pct_lo pct_hi
    reshape wide pct pct_lo pct_hi, i(contrast) j(model) string
    gen byte row_order=.
    gen str100 comparison=""
    replace row_order=1 if contrast=="workday_hour_8"
    replace row_order=2 if contrast=="workday_hour_13"
    replace row_order=3 if contrast=="workday_hour_17"
    replace row_order=4 if contrast=="weather_3"
    replace comparison="工作日8时" if row_order==1
    replace comparison="工作日13时" if row_order==2
    replace comparison="工作日17时" if row_order==3
    replace comparison="雨雪天气" if row_order==4
    sort row_order
    keep comparison contrast pctM2 pct_loM2 pct_hiM2 pctM3 pct_loM3 pct_hiM3 pctM4 pct_loM4 pct_hiM4
    order comparison contrast pctM2 pct_loM2 pct_hiM2 pctM3 pct_loM3 pct_hiM3 pctM4 pct_loM4 pct_hiM4
    export delimited using "`out'/tables/table4_robustness.csv", replace
restore

* 表5：同一测试集上的MAE、RMSE、WAPE；WAPE百分比另列。
preserve
    use "`out'/validation.dta", clear
    gen str100 method=""
    replace method="小时与日类型历史均值" if model=="seasonal"
    replace method="M1共同小时曲线" if model=="base"
    replace method="M2分日类型小时曲线" if model=="interaction"
    gen byte row_order=cond(model=="seasonal",1,cond(model=="base",2,3))
    gen double wape_pct=100*wape
    sort row_order
    order method model train_N test_N mae rmse wape wape_pct smear
    export delimited using "`out'/tables/table5_validation.csv", replace
    quietly summarize mae if model=="base", meanonly
    scalar mae_base=r(mean)
    quietly summarize mae if model=="interaction", meanonly
    scalar mae_interaction=r(mean)
    scalar mae_reduction_pct=100*(1-mae_interaction/mae_base)
    display "MAE reduction (%) = " %9.4f mae_reduction_pct
    format mae rmse wape_pct %12.4f
    list method train_N test_N mae rmse wape_pct, noobs abbreviate(28)
restore

* -----------------------------------------------------------------------------
* 图1与图2：全部使用Stata原生绘图与导出，无外部绘图步骤。
* 显式指定图名，使关闭图形显示的批处理模式也能正确导出。
* -----------------------------------------------------------------------------
preserve
    import delimited using "`out'/figures/figure1_data.csv", clear varnames(1) asdouble
    twoway ///
        (connected mean_rentals hour if workingday==1, lcolor("23 63 95") mcolor("23 63 95") msymbol(O) msize(small)) ///
        (connected mean_rentals hour if workingday==0, lcolor("191 98 37") mcolor("191 98 37") msymbol(D) msize(small)), ///
        scheme(s2color) graphregion(color(white)) plotregion(color(white)) ///
        xlabel(0 3 6 9 12 15 18 21 23) ylabel(0(120)600, angle(horizontal) grid glcolor(gs14)) ///
        yscale(range(0 600)) xtitle("Hour of day") ytitle("Observed rentals per hour") ///
        legend(order(1 "Working days" 2 "Non-working days") rows(1) position(12) ring(1) region(lstyle(none))) ///
        note("Source: course CSV; observed hours only", size(vsmall)) ///
        xsize(7.2) ysize(4.1) name(fp_figure1,replace)
    graph save fp_figure1 "`out'/figures/figure1_hour_profile.gph", replace
    graph export "`out'/figures/figure1_hour_profile.png", name(fp_figure1) width(2400) replace
    graph export "`out'/figures/figure1_hour_profile.pdf", name(fp_figure1) replace
restore

preserve
    use "`out'/effects.dta", clear
    keep if model=="M2" & substr(contrast,1,13)=="workday_hour_"
    gen byte hour=real(substr(contrast,14,.))
    isid hour
    assert _N==24
    sort hour
    export delimited using "`out'/figures/figure2_data.csv", replace
    twoway ///
        (rcap pct_lo pct_hi hour, lcolor(gs8) lwidth(thin)) ///
        (connected pct hour, lcolor("23 63 95") mcolor("23 63 95") msymbol(O) msize(small)), ///
        scheme(s2color) graphregion(color(white)) plotregion(color(white)) ///
        xlabel(0 3 6 9 12 15 18 21 23) ylabel(-100 0 200 400 600 800, angle(horizontal) grid glcolor(gs14)) ///
        yscale(range(-100 800)) yline(0,lcolor(gs9) lpattern(dash)) ///
        xtitle("Hour of day") ytitle("Geometric-mean difference (%)") ///
        legend(order(2 "Adjusted working-day difference" 1 "95% CI") rows(1) position(12) ring(1) region(lstyle(none))) ///
        note("M2; 95% CIs clustered by date", size(vsmall)) ///
        xsize(7.2) ysize(4.1) name(fp_figure2,replace)
    graph save fp_figure2 "`out'/figures/figure2_workday_effects.gph", replace
    graph export "`out'/figures/figure2_workday_effects.png", name(fp_figure2) width(2400) replace
    graph export "`out'/figures/figure2_workday_effects.pdf", name(fp_figure2) replace
restore

display "表1--表5：`out'/tables/"
display "图1--图2：`out'/figures/"
display "全部系数、标准误、检验和预测：`out'/ 下相应CSV及日志。"
display "FINAL_PROJECT_REPRODUCTION_COMPLETE"
log close final_project_submission
