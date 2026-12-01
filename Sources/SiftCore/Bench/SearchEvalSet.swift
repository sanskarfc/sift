import Foundation

/// The labelled part of the search eval (`sift bench --search`): documents a query must find, in English, Hindi and
/// seven other Indian languages, and the queries that should find them. Distractors are generated around them
/// (`SearchEval.distractors`). Every name, number and company detail is made up; real company names appear only as
/// the kind of sender a person in India gets these documents from.
enum SearchEvalSet {
    struct Doc { let id: String; let lang: String; let text: String }
    /// `group`: en, hi (Devanagari), mixed (romanised or code-mixed), indic (other Indian scripts).
    struct Query { let group: String; let text: String; let relevant: [String] }

    static let docs: [Doc] = [
        // MARK: English
        Doc(id: "e01", lang: "en", text: """
            Adani Electricity Mumbai Limited
            Electricity Bill — September 2026
            Consumer no. 1520 4471 22, Andheri West, Mumbai
            Units consumed: 412 kWh (previous reading 18,233, present reading 18,645)
            Energy charges ₹3,214.00, fixed charges ₹410.00, electricity duty ₹246.00
            Total amount payable ₹3,870.00. Due date 12 Oct 2026.
            """),
        Doc(id: "e02", lang: "en", text: """
            Bangalore Water Supply and Sewerage Board
            Water bill for August 2026, RR no. W-88213, Jayanagar 4th Block
            Consumption 18 kilolitres. Water charges ₹512, sanitary charges ₹128.
            Amount due ₹640. Please pay by 20 September 2026 to avoid disconnection.
            """),
        Doc(id: "e03", lang: "en", text: """
            Indraprastha Gas Limited — PNG bill
            BP no. 5009 3321, Dwarka Sector 12, New Delhi
            Billing period 01 Jun 2026 to 31 Jul 2026. Gas consumed 21.4 SCM.
            Amount payable ₹1,046.50 by 14 Aug 2026.
            """),
        Doc(id: "e04", lang: "en", text: """
            Airtel Postpaid — bill for October 2026
            Mobile 98xxxx4410. Plan Infinity 999.
            International roaming (UAE, Dubai) 4–9 Oct: data 3.2 GB, calls 41 min, charges ₹2,300.00
            Monthly rental ₹999.00. GST ₹593.82. Total due ₹3,892.82 on 05 Nov 2026.
            """),
        Doc(id: "e05", lang: "en", text: """
            ACT Fibernet broadband invoice
            Account 1034-5521, Indiranagar, Bengaluru. Plan: ACT Blaze 300 Mbps, unlimited data.
            Period Nov 2026. Subscription ₹1,199.00 + GST ₹215.82 = ₹1,414.82.
            Router rental waived.
            """),
        Doc(id: "e06", lang: "en", text: """
            HDFC Bank Regalia Credit Card — Statement
            Statement date 18 Sep 2026. Card ending 7781.
            Purchases: Croma Electronics, Samsung 55-inch television ₹52,990 (converted to 6-month EMI); Swiggy ₹684; Uber ₹412
            Total amount due ₹48,210.00. Minimum due ₹2,410.00. Payment due 08 Oct 2026.
            """),
        Doc(id: "e07", lang: "en", text: """
            Infosys Limited — Payslip for March 2026
            Employee: Kavya Raman, Emp ID 774120, Designation: Senior Systems Engineer
            Basic ₹62,000; HRA ₹31,000; Special allowance ₹38,600; Provident fund −₹7,440; Professional tax −₹200; Income tax −₹11,560
            Net pay ₹1,12,400. Credited to account ending 0921.
            """),
        Doc(id: "e08", lang: "en", text: """
            FORM No. 16 — Certificate under section 203 of the Income-tax Act, 1961
            Part A. Name of employer: Wipro Limited. Employee PAN: ABCPR1234K. Assessment year 2026-27.
            Total tax deducted at source ₹1,84,300 for the financial year 2025-26.
            Part B: gross salary ₹16,20,000; deductions under section 80C ₹1,50,000.
            """),
        Doc(id: "e09", lang: "en", text: """
            LEAVE AND LICENCE AGREEMENT
            This agreement is made at Pune between Mr. Suresh Kulkarni (Licensor) and Ms. Nisha Patil (Licensee)
            for Flat No. 302, Lakeview Apartments, Baner, Pune for a period of eleven months from 1 June 2026.
            Monthly licence fee ₹28,000. Refundable security deposit ₹1,00,000. Lock-in period three months.
            """),
        Doc(id: "e10", lang: "en", text: """
            Green Meadows Co-operative Housing Society Ltd.
            Maintenance receipt no. 4417. Flat B-1104.
            Received ₹9,600 towards maintenance for the quarter July–September 2026, including sinking fund ₹600 and repair fund ₹900.
            """),
        Doc(id: "e11", lang: "en", text: """
            State Bank of India — Home Loan Sanction Letter
            Dear Mr. Vikram Sethi, we are pleased to sanction a home loan of ₹45,00,000 for the purchase of a flat in Whitefield, Bengaluru.
            Tenure 240 months. Rate of interest 8.50% p.a. (floating, linked to EBLR). EMI ₹39,052.
            The sanction is valid for 6 months.
            """),
        Doc(id: "e12", lang: "en", text: """
            ICICI Lombard — Two-wheeler insurance policy renewal
            Vehicle: Honda Activa 6G, registration MH-12-QT-4410. Policy period 03 Jan 2026 to 02 Jan 2027.
            Comprehensive cover, IDV ₹58,000. Premium ₹1,842 including GST. No claim bonus 25%.
            """),
        Doc(id: "e13", lang: "en", text: """
            Star Health and Allied Insurance — Family Health Optima
            Policy no. P/141100/01/2026/008812. Insured: Rahul Gupta, Meera Gupta, Ishaan Gupta.
            Sum insured ₹10,00,000 floater. Annual premium ₹24,316. Cashless hospitalisation at network hospitals.
            """),
        Doc(id: "e14", lang: "en", text: """
            Life Insurance Corporation of India — Premium Receipt
            Policy no. 912 448 330, plan Jeevan Anand (915). Life assured: Sunita Deshmukh.
            Premium paid ₹18,240 for the half-year due 28/08/2026. Next due 28/02/2027.
            """),
        Doc(id: "e15", lang: "en", text: """
            Dr. Anil Mehra, MBBS, MD (Medicine) — City Care Clinic
            Patient: Rohan Verma, 34 y. Complaints: fever for 3 days, sore throat, body ache.
            Rx: Tab Azithromycin 500 mg once daily × 3 days; Tab Paracetamol 650 mg SOS for fever; warm saline gargles.
            Review after 5 days if fever persists.
            """),
        Doc(id: "e16", lang: "en", text: """
            Thyrocare — Complete Blood Count (CBC)
            Patient: Meera Gupta, F, 38. Sample collected 12 Sep 2026.
            Haemoglobin 11.2 g/dL (low; reference 12–15). RBC 4.1 million/µL. WBC 7,800 /µL. Platelets 2.6 lakh/µL.
            Remark: mild anaemia; correlate clinically.
            """),
        Doc(id: "e17", lang: "en", text: """
            Dr. Lal PathLabs — Thyroid Profile
            Patient: Sunita Deshmukh. T3 1.1 ng/mL, T4 7.9 µg/dL, TSH 6.8 µIU/mL (high; reference 0.4–4.5).
            Suggestive of subclinical hypothyroidism.
            """),
        Doc(id: "e18", lang: "en", text: """
            Smile Dental Clinic, Koramangala
            Invoice for Ishaan Gupta. Root canal treatment, lower left molar (36), 3 sittings; ceramic crown.
            Total ₹7,500 paid by UPI.
            """),
        Doc(id: "e19", lang: "en", text: """
            Lenskart — Eye test report
            Customer: Kavya Raman. Right eye SPH −1.75, Left eye SPH −2.00, CYL −0.50 axis 180.
            Recommended: blue-light filter lenses. Next check-up in 12 months.
            """),
        Doc(id: "e20", lang: "en", text: """
            Happy Paws Veterinary Hospital — Vaccination Certificate
            Pet: Bruno, Labrador, male, 2 years. Owner: Nisha Patil.
            Anti-rabies vaccine (Nobivac Rabies) given 10 Mar 2026; DHPPi booster given. Next rabies due 10 Mar 2027.
            """),
        Doc(id: "e21", lang: "en", text: """
            Delhi Public School, R. K. Puram — Fee Receipt
            Student: Aarav Malhotra, Class IV-B, admission no. 22871.
            Term 2 (Oct–Dec 2026): tuition fee ₹31,200, transport ₹6,000, activity fee ₹1,300. Total paid ₹38,500.
            """),
        Doc(id: "e22", lang: "en", text: """
            Progress Report 2025-26 — Class VII
            Student: Ananya Iyer. Mathematics A1, Science A2, English A1, Hindi B1, Social Science A2.
            Attendance 192/204. Remarks: excellent in mathematics olympiad; needs to read more in Hindi.
            """),
        Doc(id: "e23", lang: "en", text: """
            Central Board of Secondary Education — Class X Board Examination 2027
            Date sheet: English 17 Feb; Science 25 Feb; Mathematics (Standard) 12 March; Social Science 18 March; Hindi 21 March.
            All papers 10:30 AM to 1:30 PM. Reach the centre by 9:45 AM with admit card.
            """),
        Doc(id: "e24", lang: "en", text: """
            IRCTC Electronic Reservation Slip
            PNR 2456781234. Train 12302 Howrah Rajdhani Express. From New Delhi (NDLS) to Howrah Jn (HWH).
            Date of journey 19 Dec 2026, departure 16:50. Class 3A. Passengers: Rahul Gupta (B4, 22), Meera Gupta (B4, 23).
            Total fare ₹7,420.
            """),
        Doc(id: "e25", lang: "en", text: """
            IndiGo — Booking confirmation
            PNR K7QX2M. Flight 6E 6214, Bengaluru (BLR) to Goa Mopa (GOX), 14 Dec 2026, 07:15 → 08:30.
            Passenger: Kavya Raman. Seat 12C. Check-in baggage 15 kg. Fare ₹4,812.
            """),
        Doc(id: "e26", lang: "en", text: """
            Hotel Pearl Palace, Jaipur — Reservation
            Guest: Vikram Sethi. Check-in 26 Jan 2027, check-out 28 Jan 2027 (2 nights). Deluxe double room with breakfast.
            Booking id PP-55102. Amount ₹9,400, pay at hotel.
            """),
        Doc(id: "e27", lang: "en", text: """
            Passport Seva — Appointment Confirmation
            Passport Seva Kendra, Lucknow. Applicant: Ankit Srivastava. Fresh passport, normal.
            Appointment on 21 Nov 2026 at 10:30. ARN 26-4004817722. Carry original Aadhaar and 10th certificate.
            """),
        Doc(id: "e28", lang: "en", text: """
            Embassy of France in India — Visa decision
            Applicant: Meera Gupta. Short-stay Schengen visa (type C), multiple entry, valid 01 Apr 2027 – 30 Apr 2027, 15 days.
            Purpose: tourism. Your passport is ready for collection at VFS Global, Delhi.
            """),
        Doc(id: "e29", lang: "en", text: """
            Zomato Ltd. — Offer of Employment
            Dear Ishita Kapoor, we are delighted to offer you the position of Product Analyst in Gurugram.
            Annual CTC ₹18,00,000 including variable pay of ₹1,80,000. Joining date 5 January 2027. Notice period 60 days after confirmation.
            """),
        Doc(id: "e30", lang: "en", text: """
            To: Mr. Prakash Rao, Delivery Manager, Tata Consultancy Services
            Subject: Resignation
            I hereby resign from my position as Assistant Consultant. As per policy I will serve the notice period of 60 days; my last working day will be 31 January 2027.
            Thank you for the opportunities. — Ankit Srivastava
            """),
        Doc(id: "e31", lang: "en", text: """
            Minutes — Q1 planning meeting
            Attendees: product, marketing, sales. Decisions: marketing budget raised to ₹40 lakh; launch moved to Q2;
            hire two field sales reps in Pune. Action: Ishita to share the competitor pricing sheet by Friday.
            """),
        Doc(id: "e32", lang: "en", text: """
            Paneer Butter Masala
            Ingredients: 250 g paneer, 2 tomatoes, 10 cashews, 2 tbsp butter, 1 tsp kasuri methi, fresh cream, garam masala.
            Blend tomatoes and soaked cashews, cook in butter, add spices and paneer cubes, finish with cream and methi. Serves 3.
            """),
        Doc(id: "e33", lang: "en", text: """
            Banana bread (eggless)
            3 overripe bananas, 1½ cups whole wheat flour, ½ cup jaggery, ⅓ cup oil, 1 tsp baking soda, walnuts.
            Mash, mix, bake at 180 °C for 45 minutes. Cool before slicing.
            """),
        Doc(id: "e34", lang: "en", text: """
            With the blessings of our families, we invite you to the wedding of Rohan and Priya
            on Sunday, 7 February 2027 at Jagmandir Island Palace, Udaipur.
            Mehendi 5 Feb, sangeet 6 Feb, pheras 7 Feb at 7 PM. RSVP: Malhotra family.
            """),
        Doc(id: "e35", lang: "en", text: """
            Samsung — Warranty Card
            Product: Double door refrigerator RT42, serial 0QK9 4471. Date of purchase 02 May 2025, Vijay Sales.
            Warranty: 1 year comprehensive, 10 years on the digital inverter compressor.
            """),
        Doc(id: "e36", lang: "en", text: """
            Kataria Motors — Maruti Suzuki authorised service
            Vehicle Swift VXi, MH-14-GH-2211, odometer 40,112 km. Paid service: engine oil, oil filter, air filter, wheel alignment and balancing.
            Total ₹6,850 (labour ₹2,100, parts ₹4,750).
            """),
        Doc(id: "e37", lang: "en", text: """
            cult.fit — Membership confirmation
            Member: Rahul Gupta. cultpass ELITE, 12 months, from 1 Aug 2026 to 31 Jul 2027. Unlimited group classes and gym access.
            Paid ₹22,999.
            """),
        Doc(id: "e38", lang: "en", text: """
            Consolidated Account Statement — CAMS
            Investor: Kavya Raman. Parag Parikh Flexi Cap Fund — Direct Growth. SIP ₹10,000 monthly on the 5th.
            Units held 1,284.556. Current value ₹1,02,330. Invested ₹90,000. XIRR 14.2%.
            """),
        Doc(id: "e39", lang: "en", text: """
            Axis Bank — Fixed Deposit Advice
            Depositor: Sunita Deshmukh. Principal ₹2,00,000. Rate 7.10% p.a. Tenure 1 year, 15 Jul 2026 to 15 Jul 2027.
            Maturity amount ₹2,14,647. Interest payout on maturity. Nominee: Rohan Deshmukh.
            """),
        Doc(id: "e40", lang: "en", text: """
            Unique Identification Authority of India
            Your request for an address update in Aadhaar (URN 0049 2231 7781) has been accepted.
            New address: 22 Gomti Nagar, Lucknow. The update will reflect within 30 days.
            """),
        Doc(id: "e41", lang: "en", text: """
            Sunrise Yoga Studio — Batch timings
            Hatha yoga: Tuesday and Thursday, 6:00–7:00 AM. Pranayama and meditation: Saturday 7 AM.
            Bring your own mat. Monthly fee ₹1,500.
            """),
        Doc(id: "e42", lang: "en", text: """
            Ravi Plumbing Works — Invoice 0213
            Work done: repaired leaking kitchen sink trap, replaced the angle valve and the wash-basin waste pipe.
            Labour ₹600, material ₹450. Total ₹1,050. Paid in cash.
            """),
        Doc(id: "e43", lang: "en", text: """
            Monthly groceries list
            Atta 10 kg, toor dal 2 kg, basmati rice 5 kg, mustard oil 2 L, sugar, tea leaves, poha, sooji, rajma, haldi, jeera.
            """),
        Doc(id: "e44", lang: "en", text: """
            Diet plan for type 2 diabetes — Nutritionist Dr. Farah Khan
            Breakfast: vegetable oats or besan chilla. Lunch: 2 multigrain rotis, dal, salad. Avoid white rice, sweets and fruit juice.
            Walk 30 minutes after dinner. Check fasting sugar weekly.
            """),
        Doc(id: "e45", lang: "en", text: """
            To the Ward Officer, Bruhat Bengaluru Mahanagara Palike
            Subject: Garbage not collected in HSR Layout Sector 2
            Sir, garbage has not been collected from our street for nine days and it is overflowing near the park. Kindly arrange collection at the earliest.
            """),

        // MARK: Hindi
        Doc(id: "h01", lang: "hi", text: """
            उत्तर प्रदेश पावर कॉरपोरेशन लिमिटेड
            बिजली बिल — अक्टूबर 2026, लखनऊ
            उपभोक्ता: रामेश्वर प्रसाद, खाता संख्या 6620148833
            खपत 280 यूनिट। देय राशि ₹2,140। अंतिम तिथि 15 नवंबर 2026।
            """),
        Doc(id: "h02", lang: "hi", text: """
            दिल्ली जल बोर्ड — पानी का बिल
            के. नं. 4410 2287 1123, लक्ष्मी नगर, दिल्ली। अवधि: सितंबर 2026।
            पानी की खपत 22 किलोलीटर। कुल देय ₹735। समय पर भुगतान करें।
            """),
        Doc(id: "h03", lang: "hi", text: """
            इंडेन गैस — रिफिल बुकिंग की पुष्टि
            उपभोक्ता संख्या 7781002, वितरक: श्याम गैस सर्विस, वाराणसी।
            14.2 किलो सिलेंडर की बुकिंग संख्या 55120। कीमत ₹903। डिलीवरी दो दिन में।
            """),
        Doc(id: "h04", lang: "hi", text: """
            शर्मा डेयरी — दूध का हिसाब, नवंबर 2026
            रोज़ 2 लीटर भैंस का दूध, कुल 60 लीटर × ₹62 = ₹3,720।
            दही 3 किलो ₹240। कुल ₹3,960। भुगतान 5 दिसंबर तक।
            """),
        Doc(id: "h05", lang: "hi", text: """
            किराया रसीद
            मैं रमेश वर्मा, मकान नंबर 14, अलीगंज, लखनऊ का मालिक, श्री अंकित श्रीवास्तव से
            अक्टूबर 2026 का किराया ₹12,000 नकद प्राप्त किया।
            हस्ताक्षर: रमेश वर्मा
            """),
        Doc(id: "h06", lang: "hi", text: """
            बेसिक शिक्षा विभाग, उत्तर प्रदेश — वेतन पर्ची अगस्त 2026
            नाम: सुनीता यादव, पद: सहायक अध्यापक, प्राथमिक विद्यालय, बाराबंकी
            मूल वेतन ₹44,900, महंगाई भत्ता ₹23,348, कटौती (जीपीएफ) ₹4,000। शुद्ध वेतन ₹64,248।
            """),
        Doc(id: "h07", lang: "hi", text: """
            डॉ. आर. के. अग्रवाल — बाल रोग विशेषज्ञ
            मरीज़: अर्जुन, उम्र 8 वर्ष। शिकायत: खाँसी, जुकाम और हल्का बुखार।
            दवा: खाँसी का सिरप 5 मि.ली. दिन में तीन बार, पैरासिटामोल सिरप बुखार होने पर। भाप लें, ठंडा पानी न दें।
            """),
        Doc(id: "h08", lang: "hi", text: """
            शिवम पैथोलॉजी लैब, वाराणसी — रक्त जाँच रिपोर्ट
            मरीज़: रामेश्वर प्रसाद, पुरुष, 61 वर्ष।
            फास्टिंग शुगर 142 mg/dL (सामान्य 70–100)। खाने के बाद शुगर 210 mg/dL। HbA1c 7.4%।
            टिप्पणी: मधुमेह, डॉक्टर से सलाह लें।
            """),
        Doc(id: "h09", lang: "hi", text: """
            मातृ एवं शिशु सुरक्षा कार्ड — टीकाकरण
            बच्ची का नाम: परी, जन्म तिथि 4 जनवरी 2026।
            बीसीजी, पोलियो की खुराक, हेपेटाइटिस बी, पेंटावेलेंट-1 लगे। अगला टीका: खसरा-रूबेला 9 महीने पर।
            """),
        Doc(id: "h10", lang: "hi", text: """
            सरस्वती विद्या मंदिर, बाराबंकी — शुल्क रसीद
            छात्र: अर्जुन यादव, कक्षा 6, अनुक्रमांक 41।
            जुलाई–सितंबर तिमाही का शिक्षण शुल्क ₹4,500 और कंप्यूटर शुल्क ₹600, कुल ₹5,100 प्राप्त।
            """),
        Doc(id: "h11", lang: "hi", text: """
            सेवा में, प्रधानाचार्य महोदय, केंद्रीय विद्यालय, अलीगंज
            विषय: तीन दिन के अवकाश हेतु प्रार्थना पत्र
            महोदय, मुझे तेज़ बुखार है, इसलिए मैं 12 से 14 सितंबर तक विद्यालय नहीं आ सकूँगी। कृपया अवकाश स्वीकृत करें।
            आपकी आज्ञाकारी शिष्या, नेहा, कक्षा 9
            """),
        Doc(id: "h12", lang: "hi", text: """
            शुभ विवाह
            श्रीमती एवं श्री सुरेश शर्मा आपको अपने सुपुत्र अमित के शुभ विवाह (संग नेहा) में सादर आमंत्रित करते हैं।
            दिनांक 22 नवंबर 2026, स्थान: होटल राजमहल, जयपुर। बारात प्रस्थान शाम 7 बजे।
            """),
        Doc(id: "h13", lang: "hi", text: """
            भारतीय रेल — ई-टिकट
            पीएनआर 4218877610। गाड़ी 15017 काशी एक्सप्रेस। लखनऊ से वाराणसी।
            यात्रा तिथि 3 दिसंबर 2026, स्लीपर क्लास, कोच S5, बर्थ 33 और 34। किराया ₹530।
            """),
        Doc(id: "h14", lang: "hi", text: """
            एयर इंडिया — यात्रा की पुष्टि
            यात्री: सुनीता यादव। उड़ान AI 415, दिल्ली से पटना, 18 दिसंबर 2026, सुबह 9:40।
            बुकिंग संदर्भ XR7T2B। सामान 15 किलो। किराया ₹6,240।
            """),
        Doc(id: "h15", lang: "hi", text: """
            पंजाब नेशनल बैंक — खाता विवरण
            खाताधारक: रामेश्वर प्रसाद। बचत खाता संख्या 0412000100223344।
            01.10.2026 से 31.10.2026: पेंशन जमा ₹28,500; एटीएम निकासी ₹10,000; बिजली बिल भुगतान ₹2,140। शेष ₹61,220।
            """),
        Doc(id: "h16", lang: "hi", text: """
            प्रधानमंत्री किसान सम्मान निधि
            किसान: हरिराम पटेल, गाँव भिटौली, ज़िला सीतापुर।
            21वीं किस्त ₹2,000 आपके बैंक खाते में भेज दी गई है। लेनदेन संख्या PMK2026117720।
            """),
        Doc(id: "h17", lang: "hi", text: """
            खाद्य एवं रसद विभाग — राशन कार्ड नवीनीकरण
            कार्ड संख्या 2140 0098 1123, मुखिया: हरिराम पटेल, पात्र गृहस्थी, सदस्य 5।
            आपका राशन कार्ड 31 मार्च 2028 तक नवीनीकृत कर दिया गया है।
            """),
        Doc(id: "h18", lang: "hi", text: """
            खतौनी की नकल — राजस्व विभाग, उत्तर प्रदेश
            गाँव भिटौली, तहसील सिधौली, ज़िला सीतापुर। खाता संख्या 00412।
            खसरा नंबर 118, रकबा 0.810 हेक्टेयर, खातेदार: हरिराम पटेल पुत्र रामलाल।
            """),
        Doc(id: "h19", lang: "hi", text: """
            प्रधानमंत्री फसल बीमा योजना — पॉलिसी
            किसान: हरिराम पटेल। फसल: गेहूँ, रबी 2026-27। बीमित क्षेत्र 0.81 हेक्टेयर।
            बीमित राशि ₹54,000। किसान का प्रीमियम ₹810।
            """),
        Doc(id: "h20", lang: "hi", text: """
            श्री संकट मोचन हनुमान मंदिर, वाराणसी — दान रसीद
            श्री रामेश्वर प्रसाद से मंदिर निर्माण हेतु ₹1,100 सधन्यवाद प्राप्त। रसीद संख्या 7712।
            """),
        Doc(id: "h21", lang: "hi", text: """
            जियो — रिचार्ज सफल
            नंबर 79xxxx2210 पर ₹299 का प्लान सक्रिय। रोज़ 1.5 जीबी डेटा, असीमित कॉल, 28 दिन की वैधता।
            अगला रिचार्ज 24 दिसंबर से पहले करें।
            """),
        Doc(id: "h22", lang: "hi", text: """
            प्रथम सूचना रिपोर्ट (ई-एफ़आईआर) — थाना हज़रतगंज, लखनऊ
            शिकायतकर्ता: अंकित श्रीवास्तव। 9 नवंबर 2026 को शाम 6 बजे हज़रतगंज बाज़ार में मेरा मोबाइल फ़ोन (सैमसंग गैलेक्सी, काला) चोरी हो गया।
            आईएमईआई 3554 1209 8877 120।
            """),
        Doc(id: "h23", lang: "hi", text: """
            नगर निगम, लखनऊ — नियुक्ति पत्र
            श्री दीपक मिश्रा को कनिष्ठ लिपिक के पद पर वेतन स्तर-2 में नियुक्त किया जाता है।
            कार्यभार ग्रहण करने की अंतिम तिथि 15 दिसंबर 2026। परिवीक्षा अवधि दो वर्ष।
            """),
        Doc(id: "h24", lang: "hi", text: """
            आलू पराठा बनाने की विधि
            सामग्री: गेहूँ का आटा 2 कप, उबले आलू 4, हरी मिर्च, अदरक, धनिया, नमक, अजवाइन, घी।
            आलू का मसाला भरकर बेलें और तवे पर घी लगाकर दोनों तरफ़ सुनहरा होने तक सेकें। दही के साथ परोसें।
            """),
        Doc(id: "h25", lang: "hi", text: """
            गाजर का हलवा
            एक किलो गाजर कद्दूकस करें, एक लीटर दूध में धीमी आँच पर पकाएँ, फिर चीनी, घी, इलायची और काजू-बादाम डालें।
            सर्दियों की मिठाई, चार लोगों के लिए।
            """),
        Doc(id: "h26", lang: "hi", text: """
            मोहल्ला समिति की बैठक का कार्यवृत्त — 6 अक्टूबर 2026
            उपस्थित: 18 सदस्य। निर्णय: हर रविवार गली की सफ़ाई; पानी की टंकी की मरम्मत के लिए हर घर से ₹500 चंदा;
            स्ट्रीट लाइट की शिकायत नगर निगम को भेजी जाएगी।
            """),
        Doc(id: "h27", lang: "hi", text: """
            माध्यमिक शिक्षा परिषद — इंटरमीडिएट (कक्षा 12) परीक्षा कार्यक्रम 2027
            हिंदी: 3 मार्च; अंग्रेज़ी: 6 मार्च; भौतिक विज्ञान: 10 मार्च; रसायन विज्ञान: 13 मार्च; गणित: 17 मार्च।
            परीक्षा सुबह 8 से 11:15 बजे तक।
            """),
        Doc(id: "h28", lang: "hi", text: """
            आयुष्मान भारत — प्रधानमंत्री जन आरोग्य योजना
            लाभार्थी: हरिराम पटेल, परिवार आईडी 0911 2287।
            आपका परिवार सूचीबद्ध अस्पतालों में ₹5 लाख प्रति वर्ष तक के मुफ़्त इलाज का पात्र है।
            """),
        Doc(id: "h29", lang: "hi", text: """
            बैंक ऑफ़ बड़ौदा — ट्रैक्टर ऋण किस्त सूचना
            ऋणी: हरिराम पटेल। महिंद्रा 575 डीआई ट्रैक्टर ऋण खाता 2290 0600 1123।
            छमाही किस्त ₹48,600 देय तिथि 30 नवंबर 2026। बकाया मूलधन ₹3,10,000।
            """),
        Doc(id: "h30", lang: "hi", text: """
            हरिद्वार–ऋषिकेश यात्रा कार्यक्रम
            पहला दिन: हर की पौड़ी पर गंगा आरती। दूसरा दिन: ऋषिकेश, लक्ष्मण झूला और राम झूला, राफ़्टिंग।
            तीसरा दिन: मंसा देवी मंदिर, शाम को वापसी। होटल: गंगा व्यू, हरिद्वार।
            """),

        // MARK: Bengali
        Doc(id: "b1", lang: "bn", text: """
            সিইএসসি লিমিটেড — বিদ্যুৎ বিল
            গ্রাহক: সুব্রত বসু, বালিগঞ্জ, কলকাতা। মাস: অক্টোবর ২০২৬।
            ব্যবহার ২১০ ইউনিট। মোট প্রদেয় ₹১,৮৬০। শেষ তারিখ ১৮ নভেম্বর ২০২৬।
            """),
        Doc(id: "b2", lang: "bn", text: """
            বালিগঞ্জ সর্বজনীন দুর্গোৎসব কমিটি
            শ্রী সুব্রত বসুর কাছ থেকে দুর্গাপূজা ২০২৬ উপলক্ষে চাঁদা ₹৫০১ সাদরে গৃহীত হল। রসিদ নং ২২১।
            """),
        Doc(id: "b3", lang: "bn", text: """
            ডাঃ অরিন্দম সেন, এমডি
            রোগী: তনুশ্রী বসু, ২৯ বছর। জ্বর ও মাথাব্যথা চার দিন ধরে। ডেঙ্গু পরীক্ষা করান।
            ওষুধ: প্যারাসিটামল ৬৫০ দিনে তিনবার, প্রচুর জল খাবেন।
            """),
        Doc(id: "b4", lang: "bn", text: """
            সাউথ পয়েন্ট স্কুল, কলকাতা — ফি রসিদ
            ছাত্র: ঋজু বসু, শ্রেণি ৩। দ্বিতীয় কিস্তির টিউশন ফি ₹২২,০০০ গৃহীত।
            """),
        Doc(id: "b5", lang: "bn", text: """
            সর্ষে ইলিশ রান্নার প্রণালী
            ইলিশ মাছ ৪ টুকরো, সর্ষে বাটা, কাঁচা লঙ্কা, সর্ষের তেল, হলুদ, নুন।
            মাছে হলুদ নুন মাখিয়ে সর্ষে বাটা দিয়ে ভাপে বা অল্প আঁচে রান্না করুন। গরম ভাতের সঙ্গে পরিবেশন করুন।
            """),
        // MARK: Tamil
        Doc(id: "t1", lang: "ta", text: """
            தமிழ்நாடு மின் உற்பத்தி மற்றும் பகிர்மான கழகம் — மின் கட்டணம்
            மின் இணைப்பு எண் 04-211-778, அடையாறு, சென்னை. கணக்கீடு: செப்டம்பர்–அக்டோபர் 2026.
            பயன்பாடு 380 யூனிட். செலுத்த வேண்டிய தொகை ₹1,240.
            """),
        Doc(id: "t2", lang: "ta", text: """
            இந்திய ரயில்வே — மின் பயணச்சீட்டு
            பிஎன்ஆர் 4410298871. ரயில் 12635 வைகை எக்ஸ்பிரஸ், சென்னை எழும்பூர் முதல் மதுரை வரை.
            பயண தேதி 14 ஜனவரி 2027. பெட்டி C2, இருக்கை 41. கட்டணம் ₹535.
            """),
        Doc(id: "t3", lang: "ta", text: """
            வாடகை ஒப்பந்தம்
            வீட்டு உரிமையாளர் திரு. முருகன் மற்றும் வாடகைதாரர் திரு. கார்த்திக் இடையே, வேளச்சேரி, சென்னை வீடு எண் 12க்கு
            மாத வாடகை ₹18,000, முன்பணம் ₹1,00,000, 11 மாதங்களுக்கு.
            """),
        Doc(id: "t4", lang: "ta", text: """
            ஆனந்த் ஆய்வகம், மதுரை — இரத்த பரிசோதனை அறிக்கை
            நோயாளி: லட்சுமி, 55. வெறும் வயிற்று சர்க்கரை 156 mg/dL. கொலஸ்ட்ரால் 232 mg/dL (அதிகம்).
            """),
        Doc(id: "t5", lang: "ta", text: """
            பொங்கல் விழா அழைப்பிதழ்
            எங்கள் தெருவில் 15 ஜனவரி 2027 அன்று பொங்கல் விழா. கோலப் போட்டி, உறியடி, பொங்கல் படையல்.
            அனைவரும் குடும்பத்துடன் வருக.
            """),
        // MARK: Telugu
        Doc(id: "te1", lang: "te", text: """
            తెలంగాణ దక్షిణ విద్యుత్ పంపిణీ సంస్థ — విద్యుత్ బిల్లు
            సర్వీస్ నంబర్ 1102 3348, కూకట్‌పల్లి, హైదరాబాద్. నవంబర్ 2026.
            వినియోగం 260 యూనిట్లు. చెల్లించాల్సిన మొత్తం ₹1,515.
            """),
        Doc(id: "te2", lang: "te", text: """
            శ్రీ చైతన్య పాఠశాల, విజయవాడ — ఫీజు రసీదు
            విద్యార్థి: సాయి కిరణ్, 8వ తరగతి. రెండవ విడత ట్యూషన్ ఫీజు ₹28,000 అందింది.
            """),
        Doc(id: "te3", lang: "te", text: """
            నియామక పత్రం
            శ్రీమతి లావణ్య రెడ్డి గారికి, మా సంస్థలో సాఫ్ట్‌వేర్ ఇంజనీర్‌గా హైదరాబాద్‌లో నియమిస్తున్నాము.
            వార్షిక వేతనం ₹9,60,000. చేరవలసిన తేదీ 2 జనవరి 2027.
            """),
        Doc(id: "te4", lang: "te", text: """
            హైదరాబాదీ చికెన్ బిర్యానీ తయారీ విధానం
            బాస్మతి బియ్యం, చికెన్, పెరుగు, వేయించిన ఉల్లిపాయలు, పుదీనా, కుంకుమపువ్వు.
            చికెన్‌ను మసాలాలో నానబెట్టి, సగం ఉడికిన అన్నంతో పొరలుగా వేసి దమ్ మీద ఉడికించాలి.
            """),
        // MARK: Marathi
        Doc(id: "m1", lang: "mr", text: """
            महाराष्ट्र राज्य विद्युत वितरण कंपनी (महावितरण) — वीज बिल
            ग्राहक क्रमांक 170012288341, कोथरूड, पुणे. ऑक्टोबर 2026.
            वापर 195 युनिट. एकूण देय रक्कम ₹1,690. देय दिनांक 20 नोव्हेंबर 2026.
            """),
        Doc(id: "m2", lang: "mr", text: """
            सिद्धिविनायक सहकारी गृहनिर्माण संस्था, ठाणे — देखभाल शुल्क पावती
            सदनिका क्र. 402. ऑक्टोबर ते डिसेंबर 2026 तिमाहीचे देखभाल शुल्क ₹7,200 मिळाले.
            """),
        Doc(id: "m3", lang: "mr", text: """
            नवसाचा राजा गणेशोत्सव मंडळ
            श्री. संदीप जाधव यांच्याकडून गणेशोत्सव 2026 साठी वर्गणी ₹1,001 मिळाली. पावती क्र. 88.
            """),
        Doc(id: "m4", lang: "mr", text: """
            डॉ. स्नेहा कुलकर्णी — बालरोगतज्ज्ञ
            रुग्ण: आर्या जाधव, वय 5. ताप आणि अंगावर पुरळ. गोवर असण्याची शक्यता.
            औषध: तापासाठी पॅरासिटामॉल सिरप, भरपूर पाणी, विश्रांती.
            """),
        // MARK: Gujarati
        Doc(id: "g1", lang: "gu", text: """
            ટોરેન્ટ પાવર — વીજળી બિલ
            ગ્રાહક: હિતેશ પટેલ, નવરંગપુરા, અમદાવાદ. ઑક્ટોબર 2026.
            વપરાશ 240 યુનિટ. ચૂકવવાની રકમ ₹2,015.
            """),
        Doc(id: "g2", lang: "gu", text: """
            ભાડા કરાર
            મકાન માલિક શ્રી મહેશ શાહ અને ભાડુઆત શ્રી હિતેશ પટેલ વચ્ચે, ફ્લેટ નં. 7, સેટેલાઇટ, અમદાવાદ.
            માસિક ભાડું ₹15,000, ડિપોઝિટ ₹45,000, સમયગાળો 11 મહિના.
            """),
        Doc(id: "g3", lang: "gu", text: """
            ખમણ ઢોકળા બનાવવાની રીત
            ચણાનો લોટ, દહીં, ઈનો, આદુ-મરચાં, રાઈ અને મીઠા લીમડાનો વઘાર.
            ખીરું બનાવી 15 મિનિટ વરાળમાં બાફો, ઉપર વઘાર રેડો.
            """),
        // MARK: Kannada
        Doc(id: "k1", lang: "kn", text: """
            ಬೆಂಗಳೂರು ವಿದ್ಯುತ್ ಸರಬರಾಜು ಕಂಪನಿ (ಬೆಸ್ಕಾಂ) — ವಿದ್ಯುತ್ ಬಿಲ್
            ಖಾತೆ ಸಂಖ್ಯೆ 7700 2211 09, ಮಲ್ಲೇಶ್ವರಂ, ಬೆಂಗಳೂರು. ಸೆಪ್ಟೆಂಬರ್ 2026.
            ಬಳಕೆ 150 ಯೂನಿಟ್. ಪಾವತಿಸಬೇಕಾದ ಮೊತ್ತ ₹1,105.
            """),
        Doc(id: "k2", lang: "kn", text: """
            ಮಣಿಪಾಲ್ ಆಸ್ಪತ್ರೆ, ಬೆಂಗಳೂರು — ಆಸ್ಪತ್ರೆ ಬಿಲ್
            ರೋಗಿ: ಶಿವಕುಮಾರ್. ಮೊಣಕಾಲು ಶಸ್ತ್ರಚಿಕಿತ್ಸೆ, 4 ದಿನ ದಾಖಲು. ಒಟ್ಟು ಮೊತ್ತ ₹1,85,000. ವಿಮೆ ಮೂಲಕ ₹1,50,000.
            """),
        // MARK: Malayalam
        Doc(id: "ml1", lang: "ml", text: """
            കേരള സംസ്ഥാന വൈദ്യുതി ബോർഡ് — വൈദ്യുതി ബിൽ
            കൺസ്യൂമർ നമ്പർ 1155 0099 4421, കാക്കനാട്, എറണാകുളം. ഉപഭോഗം 310 യൂണിറ്റ്.
            അടയ്ക്കേണ്ട തുക ₹2,380. അവസാന തീയതി 25 നവംബർ 2026.
            """),
        Doc(id: "ml2", lang: "ml", text: """
            ഓണസദ്യ — വിഭവങ്ങൾ
            ചോറ്, സാമ്പാർ, അവിയൽ, തോരൻ, കാളൻ, ഓലൻ, പപ്പടം, പായസം (പാലട പ്രഥമൻ), ഉപ്പേരി.
            തിരുവോണം 2026, തറവാട്ടിൽ ഉച്ചയ്ക്ക് 12 മണിക്ക്.
            """),
    ]

    static let queries: [Query] = [
        // MARK: English → English (65)
        Query(group: "en", text: "adani electricity bill september", relevant: ["e01"]),
        Query(group: "en", text: "how many units of power did we use in Andheri", relevant: ["e01"]),
        Query(group: "en", text: "bangalore water bill", relevant: ["e02"]),
        Query(group: "en", text: "piped gas bill delhi", relevant: ["e03"]),
        Query(group: "en", text: "phone bill with roaming charges from the Dubai trip", relevant: ["e04"]),
        Query(group: "en", text: "airtel postpaid october", relevant: ["e04"]),
        Query(group: "en", text: "internet bill 300 mbps", relevant: ["e05"]),
        Query(group: "en", text: "credit card statement where I bought the TV", relevant: ["e06"]),
        Query(group: "en", text: "hdfc regalia statement", relevant: ["e06"]),
        Query(group: "en", text: "infosys salary slip march", relevant: ["e07"]),
        Query(group: "en", text: "how much tax did my employer deduct last year", relevant: ["e08"]),
        Query(group: "en", text: "form 16 wipro", relevant: ["e08"]),
        Query(group: "en", text: "rental agreement for the flat in Baner", relevant: ["e09"]),
        Query(group: "en", text: "security deposit for the Pune apartment", relevant: ["e09"]),
        Query(group: "en", text: "society maintenance receipt", relevant: ["e10", "m2"]),
        Query(group: "en", text: "home loan sanction letter SBI", relevant: ["e11"]),
        Query(group: "en", text: "what EMI did the bank approve for the Whitefield flat", relevant: ["e11"]),
        Query(group: "en", text: "scooter insurance renewal", relevant: ["e12"]),
        Query(group: "en", text: "family health insurance policy", relevant: ["e13"]),
        Query(group: "en", text: "LIC premium paid", relevant: ["e14"]),
        Query(group: "en", text: "antibiotic the doctor gave me for my throat infection", relevant: ["e15"]),
        Query(group: "en", text: "dr mehra prescription", relevant: ["e15"]),
        Query(group: "en", text: "blood report showing low haemoglobin", relevant: ["e16"]),
        Query(group: "en", text: "anaemia test results for Meera", relevant: ["e16"]),
        Query(group: "en", text: "thyroid test TSH high", relevant: ["e17"]),
        Query(group: "en", text: "dentist bill for the root canal", relevant: ["e18"]),
        Query(group: "en", text: "my spectacle power", relevant: ["e19"]),
        Query(group: "en", text: "dog rabies vaccination certificate", relevant: ["e20"]),
        Query(group: "en", text: "when is Bruno's next shot due", relevant: ["e20"]),
        Query(group: "en", text: "DPS school fees term 2", relevant: ["e21"]),
        Query(group: "en", text: "Ananya's report card", relevant: ["e22"]),
        Query(group: "en", text: "grades in maths and science class 7", relevant: ["e22"]),
        Query(group: "en", text: "class 10 board exam date sheet", relevant: ["e23"]),
        Query(group: "en", text: "when is the maths board exam", relevant: ["e23"]),
        Query(group: "en", text: "rajdhani train ticket to kolkata", relevant: ["e24"]),
        Query(group: "en", text: "PNR for the Delhi to Howrah train in December", relevant: ["e24"]),
        Query(group: "en", text: "indigo flight to goa", relevant: ["e25"]),
        Query(group: "en", text: "hotel booking in Jaipur", relevant: ["e26"]),
        Query(group: "en", text: "passport appointment lucknow", relevant: ["e27"]),
        Query(group: "en", text: "schengen visa for the France trip", relevant: ["e28"]),
        Query(group: "en", text: "offer letter from zomato", relevant: ["e29"]),
        Query(group: "en", text: "how much salary did Zomato offer", relevant: ["e29"]),
        Query(group: "en", text: "my resignation letter to TCS", relevant: ["e30"]),
        Query(group: "en", text: "notes from the planning meeting about the marketing budget", relevant: ["e31"]),
        Query(group: "en", text: "paneer butter masala recipe", relevant: ["e32"]),
        Query(group: "en", text: "eggless cake recipe with bananas", relevant: ["e33"]),
        Query(group: "en", text: "Rohan and Priya wedding invitation", relevant: ["e34"]),
        Query(group: "en", text: "destination wedding in Udaipur in February", relevant: ["e34"]),
        Query(group: "en", text: "fridge warranty", relevant: ["e35"]),
        Query(group: "en", text: "is the compressor still under warranty", relevant: ["e35"]),
        Query(group: "en", text: "car service bill swift", relevant: ["e36"]),
        Query(group: "en", text: "gym membership", relevant: ["e37"]),
        Query(group: "en", text: "mutual fund SIP statement", relevant: ["e38"]),
        Query(group: "en", text: "how much are my flexi cap investments worth", relevant: ["e38"]),
        Query(group: "en", text: "axis bank fixed deposit maturity", relevant: ["e39"]),
        Query(group: "en", text: "aadhaar address change request", relevant: ["e40"]),
        Query(group: "en", text: "yoga class timings", relevant: ["e41"]),
        Query(group: "en", text: "plumber invoice kitchen sink", relevant: ["e42"]),
        Query(group: "en", text: "who fixed the leaking tap and what did it cost", relevant: ["e42"]),
        Query(group: "en", text: "monthly grocery shopping list", relevant: ["e43"]),
        Query(group: "en", text: "what should a diabetic eat for breakfast", relevant: ["e44"]),
        Query(group: "en", text: "complaint to the corporation about garbage", relevant: ["e45"]),
        Query(group: "en", text: "trash not picked up in HSR layout", relevant: ["e45"]),
        Query(group: "en", text: "medicine for my child's fever", relevant: ["h07", "m4"]),
        Query(group: "en", text: "pet vet records", relevant: ["e20"]),
        // MARK: English → Indian languages (15)
        Query(group: "en", text: "electricity bill kolkata CESC", relevant: ["b1"]),
        Query(group: "en", text: "Lucknow electricity bill october", relevant: ["h01"]),
        Query(group: "en", text: "Delhi Jal Board water bill", relevant: ["h02"]),
        Query(group: "en", text: "LPG cylinder booking indane", relevant: ["h03"]),
        Query(group: "en", text: "milk bill from the dairy for November", relevant: ["h04"]),
        Query(group: "en", text: "rent receipt from the landlord in Lucknow", relevant: ["h05"]),
        Query(group: "en", text: "fasting blood sugar report Varanasi", relevant: ["h08"]),
        Query(group: "en", text: "baby vaccination card", relevant: ["h09"]),
        Query(group: "en", text: "Amit and Neha wedding card Jaipur", relevant: ["h12"]),
        Query(group: "en", text: "train ticket from Lucknow to Varanasi", relevant: ["h13"]),
        Query(group: "en", text: "PM Kisan installment", relevant: ["h16"]),
        Query(group: "en", text: "crop insurance for wheat", relevant: ["h19"]),
        Query(group: "en", text: "police complaint about my stolen phone", relevant: ["h22"]),
        Query(group: "en", text: "Chennai to Madurai train ticket", relevant: ["t2"]),
        Query(group: "en", text: "Hyderabadi biryani recipe", relevant: ["te4"]),

        // MARK: Hindi (60)
        Query(group: "hi", text: "लखनऊ का बिजली बिल", relevant: ["h01"]),
        Query(group: "hi", text: "लखनऊ में अक्टूबर में कितनी यूनिट बिजली खर्च हुई", relevant: ["h01"]),
        Query(group: "hi", text: "दिल्ली जल बोर्ड का बिल", relevant: ["h02"]),
        Query(group: "hi", text: "गैस सिलेंडर की बुकिंग", relevant: ["h03"]),
        Query(group: "hi", text: "दूध वाले का हिसाब", relevant: ["h04"]),
        Query(group: "hi", text: "मकान किराए की रसीद", relevant: ["h05"]),
        Query(group: "hi", text: "अध्यापक की वेतन पर्ची अगस्त", relevant: ["h06"]),
        Query(group: "hi", text: "बच्चे की खाँसी की दवा", relevant: ["h07"]),
        Query(group: "hi", text: "डॉक्टर अग्रवाल की पर्ची", relevant: ["h07"]),
        Query(group: "hi", text: "शुगर की जाँच रिपोर्ट", relevant: ["h08", "t4"]),
        Query(group: "hi", text: "मधुमेह की रिपोर्ट HbA1c", relevant: ["h08"]),
        Query(group: "hi", text: "बच्ची का टीकाकरण कार्ड", relevant: ["h09"]),
        Query(group: "hi", text: "अगला टीका कब लगना है", relevant: ["h09"]),
        Query(group: "hi", text: "स्कूल फीस की रसीद कक्षा 6", relevant: ["h10"]),
        Query(group: "hi", text: "छुट्टी के लिए प्रार्थना पत्र", relevant: ["h11"]),
        Query(group: "hi", text: "बुखार की वजह से स्कूल से अवकाश", relevant: ["h11"]),
        Query(group: "hi", text: "अमित और नेहा की शादी का कार्ड", relevant: ["h12"]),
        Query(group: "hi", text: "जयपुर में शादी कब है", relevant: ["h12"]),
        Query(group: "hi", text: "वाराणसी की ट्रेन टिकट", relevant: ["h13"]),
        Query(group: "hi", text: "काशी एक्सप्रेस का पीएनआर", relevant: ["h13"]),
        Query(group: "hi", text: "पटना की फ्लाइट", relevant: ["h14"]),
        Query(group: "hi", text: "पंजाब नेशनल बैंक का खाता विवरण", relevant: ["h15"]),
        Query(group: "hi", text: "पेंशन कब जमा हुई", relevant: ["h15"]),
        Query(group: "hi", text: "किसान सम्मान निधि की किस्त", relevant: ["h16"]),
        Query(group: "hi", text: "राशन कार्ड का नवीनीकरण", relevant: ["h17"]),
        Query(group: "hi", text: "ज़मीन के कागज़ खसरा नंबर", relevant: ["h18"]),
        Query(group: "hi", text: "खेत की खतौनी", relevant: ["h18"]),
        Query(group: "hi", text: "गेहूँ की फसल का बीमा", relevant: ["h19"]),
        Query(group: "hi", text: "मंदिर में दान की रसीद", relevant: ["h20"]),
        Query(group: "hi", text: "जियो रिचार्ज", relevant: ["h21"]),
        Query(group: "hi", text: "मोबाइल चोरी की एफआईआर", relevant: ["h22"]),
        Query(group: "hi", text: "नगर निगम में नौकरी का नियुक्ति पत्र", relevant: ["h23"]),
        Query(group: "hi", text: "आलू पराठा कैसे बनाते हैं", relevant: ["h24"]),
        Query(group: "hi", text: "सर्दियों की मिठाई की विधि", relevant: ["h25"]),
        Query(group: "hi", text: "मोहल्ला समिति की बैठक", relevant: ["h26"]),
        Query(group: "hi", text: "पानी की टंकी की मरम्मत का चंदा", relevant: ["h26"]),
        Query(group: "hi", text: "बारहवीं की परीक्षा की समय सारिणी", relevant: ["h27"]),
        Query(group: "hi", text: "आयुष्मान कार्ड", relevant: ["h28"]),
        Query(group: "hi", text: "मुफ़्त इलाज वाला स्वास्थ्य बीमा", relevant: ["h28"]),
        Query(group: "hi", text: "ट्रैक्टर लोन की किस्त", relevant: ["h29"]),
        Query(group: "hi", text: "हरिद्वार ऋषिकेश घूमने का कार्यक्रम", relevant: ["h30"]),
        // Hindi → English (cross-language)
        Query(group: "hi", text: "मुंबई का बिजली बिल", relevant: ["e01"]),
        Query(group: "hi", text: "दुबई यात्रा के रोमिंग वाला फ़ोन बिल", relevant: ["e04"]),
        Query(group: "hi", text: "क्रेडिट कार्ड का बिल जिसमें टीवी खरीदा", relevant: ["e06"]),
        Query(group: "hi", text: "इन्फोसिस की सैलरी स्लिप", relevant: ["e07"]),
        Query(group: "hi", text: "पुणे वाले फ्लैट का किराया अनुबंध", relevant: ["e09"]),
        Query(group: "hi", text: "होम लोन की मंज़ूरी का पत्र", relevant: ["e11"]),
        Query(group: "hi", text: "स्कूटर का बीमा", relevant: ["e12"]),
        Query(group: "hi", text: "गले के इन्फेक्शन की दवा", relevant: ["e15"]),
        Query(group: "hi", text: "खून की कमी वाली रिपोर्ट", relevant: ["e16"]),
        Query(group: "hi", text: "थायराइड की जाँच", relevant: ["e17"]),
        Query(group: "hi", text: "दाँत के इलाज का बिल", relevant: ["e18"]),
        Query(group: "hi", text: "कुत्ते का रेबीज़ टीका", relevant: ["e20"]),
        Query(group: "hi", text: "दसवीं बोर्ड परीक्षा की तारीखें", relevant: ["e23"]),
        Query(group: "hi", text: "दिल्ली से कोलकाता की राजधानी ट्रेन", relevant: ["e24"]),
        Query(group: "hi", text: "गोवा की फ्लाइट", relevant: ["e25"]),
        Query(group: "hi", text: "पासपोर्ट का अपॉइंटमेंट", relevant: ["e27"]),
        Query(group: "hi", text: "इस्तीफ़ा पत्र", relevant: ["e30"]),
        Query(group: "hi", text: "पनीर बटर मसाला बनाने की विधि", relevant: ["e32"]),
        Query(group: "hi", text: "फ्रिज की वारंटी", relevant: ["e35"]),

        // MARK: Romanised and code-mixed (30)
        Query(group: "mixed", text: "bijli ka bill october lucknow", relevant: ["h01"]),
        Query(group: "mixed", text: "bijli bill mumbai september", relevant: ["e01"]),
        Query(group: "mixed", text: "paani ka bill delhi", relevant: ["h02"]),
        Query(group: "mixed", text: "gas cylinder booking indane", relevant: ["h03"]),
        Query(group: "mixed", text: "doodh ka hisaab november", relevant: ["h04"]),
        Query(group: "mixed", text: "kiraye ki raseed lucknow", relevant: ["h05"]),
        Query(group: "mixed", text: "teacher ki salary slip august", relevant: ["h06"]),
        Query(group: "mixed", text: "bachche ki khansi ki dawai", relevant: ["h07"]),
        Query(group: "mixed", text: "sugar test report varanasi", relevant: ["h08"]),
        Query(group: "mixed", text: "baby ka tikakaran card", relevant: ["h09"]),
        Query(group: "mixed", text: "school fees receipt class 6 arjun", relevant: ["h10"]),
        Query(group: "mixed", text: "chutti ki application bukhar", relevant: ["h11"]),
        Query(group: "mixed", text: "amit neha shaadi card", relevant: ["h12"]),
        Query(group: "mixed", text: "lucknow se varanasi train ticket", relevant: ["h13"]),
        Query(group: "mixed", text: "delhi se patna flight", relevant: ["h14"]),
        Query(group: "mixed", text: "PNB bank statement pension", relevant: ["h15"]),
        Query(group: "mixed", text: "kisan samman nidhi kist", relevant: ["h16"]),
        Query(group: "mixed", text: "ration card renewal", relevant: ["h17"]),
        Query(group: "mixed", text: "zameen ke kagaz khatauni", relevant: ["h18"]),
        Query(group: "mixed", text: "mandir daan raseed", relevant: ["h20"]),
        Query(group: "mixed", text: "mobile chori FIR hazratganj", relevant: ["h22"]),
        Query(group: "mixed", text: "aloo paratha recipe", relevant: ["h24"]),
        Query(group: "mixed", text: "gajar ka halwa", relevant: ["h25"]),
        Query(group: "mixed", text: "12th board exam time table", relevant: ["h27"]),
        Query(group: "mixed", text: "ayushman card", relevant: ["h28"]),
        Query(group: "mixed", text: "tractor loan ki kist", relevant: ["h29"]),
        Query(group: "mixed", text: "haridwar rishikesh trip plan", relevant: ["h30"]),
        Query(group: "mixed", text: "credit card ka bill TV wala", relevant: ["e06"]),
        Query(group: "mixed", text: "dog ka vaccination certificate", relevant: ["e20"]),
        Query(group: "mixed", text: "Pune flat ka rent agreement", relevant: ["e09"]),

        // MARK: Other Indian languages (30)
        Query(group: "indic", text: "কলকাতার বিদ্যুৎ বিল", relevant: ["b1"]),
        Query(group: "indic", text: "দুর্গাপূজার চাঁদার রসিদ", relevant: ["b2"]),
        Query(group: "indic", text: "জ্বরের প্রেসক্রিপশন", relevant: ["b3"]),
        Query(group: "indic", text: "স্কুলের ফি", relevant: ["b4"]),
        Query(group: "indic", text: "ইলিশ মাছের রেসিপি", relevant: ["b5"]),
        Query(group: "indic", text: "சென்னை மின் கட்டணம்", relevant: ["t1"]),
        Query(group: "indic", text: "மதுரை ரயில் டிக்கெட்", relevant: ["t2"]),
        Query(group: "indic", text: "வீட்டு வாடகை ஒப்பந்தம்", relevant: ["t3"]),
        Query(group: "indic", text: "சர்க்கரை பரிசோதனை அறிக்கை", relevant: ["t4", "h08"]),
        Query(group: "indic", text: "பொங்கல் விழா", relevant: ["t5"]),
        Query(group: "indic", text: "హైదరాబాద్ విద్యుత్ బిల్లు", relevant: ["te1"]),
        Query(group: "indic", text: "పాఠశాల ఫీజు రసీదు", relevant: ["te2"]),
        Query(group: "indic", text: "ఉద్యోగ నియామక పత్రం", relevant: ["te3"]),
        Query(group: "indic", text: "బిర్యానీ ఎలా చేయాలి", relevant: ["te4"]),
        Query(group: "indic", text: "पुण्याचे वीज बिल", relevant: ["m1"]),
        Query(group: "indic", text: "सोसायटी देखभाल पावती", relevant: ["m2", "e10"]),
        Query(group: "indic", text: "गणपती वर्गणी पावती", relevant: ["m3"]),
        Query(group: "indic", text: "मुलीच्या तापाचे औषध", relevant: ["m4"]),
        Query(group: "indic", text: "અમદાવાદ વીજળી બિલ", relevant: ["g1"]),
        Query(group: "indic", text: "ભાડા કરાર", relevant: ["g2"]),
        Query(group: "indic", text: "ઢોકળા રેસીપી", relevant: ["g3"]),
        Query(group: "indic", text: "ಬೆಂಗಳೂರು ವಿದ್ಯುತ್ ಬಿಲ್", relevant: ["k1"]),
        Query(group: "indic", text: "ಆಸ್ಪತ್ರೆ ಬಿಲ್ ಮೊಣಕಾಲು", relevant: ["k2"]),
        Query(group: "indic", text: "കെഎസ്ഇബി വൈദ്യുതി ബിൽ", relevant: ["ml1"]),
        Query(group: "indic", text: "ഓണസദ്യ വിഭവങ്ങൾ", relevant: ["ml2"]),
        // Other Indian languages → English (cross-language)
        Query(group: "indic", text: "মুম্বাইয়ের বিদ্যুৎ বিল", relevant: ["e01"]),
        Query(group: "indic", text: "கோவா விமான டிக்கெட்", relevant: ["e25"]),
        Query(group: "indic", text: "పన్నీర్ బటర్ మసాలా", relevant: ["e32"]),
        Query(group: "indic", text: "गृहकर्ज मंजुरी पत्र", relevant: ["e11"]),
        Query(group: "indic", text: "ಹಲ್ಲಿನ ಚಿಕಿತ್ಸೆಯ ಬಿಲ್", relevant: ["e18"]),
    ]

    /// Ask questions the files cannot answer: Sift must say Not found.
    static let unanswerable: [String] = [
        "How much did I pay for car insurance?", "When does my driving licence expire?", "What is my PF balance?",
        "How much interest is due on my gold loan?", "How much did I spend on petrol in October?", "What is my Netflix subscription fee?",
        "When is my property tax due?", "How much did the Goa hotel cost?", "What did the cardiologist say about my ECG?",
        "When is my next dental cleaning?", "How much was the school bus fee for Ananya?", "What is the electricity bill for Chandigarh?",
        "Where is my birth certificate?", "How much was my Amazon order of headphones?", "When does my car PUC certificate expire?",
        "मेरी कार का बीमा कितने का है?", "ड्राइविंग लाइसेंस कब खत्म होगा?", "सोने के कर्ज़ का ब्याज कितना है?",
        "पेट्रोल पर कितना खर्च हुआ?", "जन्म प्रमाण पत्र कहाँ है?", "मेरा पीएफ बैलेंस कितना है?",
        "gold loan ka byaj kitna hai", "car insurance kab renew hoga", "driving licence expiry date",
        "petrol ka kharcha october", "Netflix ka bill",
        "কলকাতার জলের বিল কত?", "சொத்து வரி எப்போது?", "కారు బీమా ఎంత?", "पेट्रोलचा खर्च किती?",
    ]
}
