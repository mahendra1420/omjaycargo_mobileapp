class AppUrl{

  static const String apiKey = "4a7PhUYdDxbT3W014b2EuAsK9RkRgcA3W43PBXZutkLNMOuqeS";

  //staging server url
  static const String baseURL = "https://luckyenterprise.co/public/api/customer";

  static String login = "$baseURL/login";
  static String dashBoard = "$baseURL/customer_dashboard";
  static String fetchBookingDetails = "$baseURL/fetch_booking_details";
  static String creditBillList = "$baseURL/invoice";
  static String creditBillInvoice = "$baseURL/credit_bill_invoice";
  static String accountLedger = "$baseURL/account_ledger";
  static String complains = "$baseURL/complains";
  static String bulkComplain = "$baseURL/bulk_complain";
  static String addMessage = "$baseURL/add_message";
  static String messageChatList = "$baseURL/message_chat_list";
  static String complainCategory = "$baseURL/complain_category";
  static String complainSubCategory = "$baseURL/complain_sub_category";
  static String addComplain = "$baseURL/add_complain";
  static String barcode = "$baseURL/barcode";
  static String servicesAvailability = "$baseURL/services_availability";
  static String changePassword = "$baseURL/change_password";
  static String rateCalculator = "$baseURL/rate_calculator";
  static String forgetPassword = "$baseURL/forget_password";
  static String countryName = "https://luckyenterprise.co/public/api/Zoning";

  // Staff HRMS attendance, face data, and leave endpoints
  static const String hrmsBaseURL = "https://hrms.luckyenterprise.co/api";

  static String faceDataSave = "$hrmsBaseURL/face-data";
  static String faceDataByUser(dynamic userId) => "$hrmsBaseURL/face-data/$userId";

  static String attendanceClockIn = "$hrmsBaseURL/attendance/clock-in";
  static String attendanceClockOut = "$hrmsBaseURL/attendance/clock-out";
  static String attendanceLocation = "$hrmsBaseURL/attendance/location";
  static String attendanceLocationHistory(dynamic employeeId) =>
      "$hrmsBaseURL/attendance/location-history/$employeeId";
  static String attendanceHistory(dynamic employeeId) =>
      "$hrmsBaseURL/attendance/history/$employeeId";

  static String leaveTypes = "$hrmsBaseURL/leave-types";
  static String leaveApplications = "$hrmsBaseURL/leave-applications";
  static String leaveApplicationsByEmployee(dynamic employeeId) =>
      "$hrmsBaseURL/leave-applications/$employeeId";

  static String personalExpenses = "$hrmsBaseURL/personal-expenses";
  static String personalExpensesByEmployee(dynamic employeeId) =>
      "$hrmsBaseURL/personal-expenses/$employeeId";

  static String payrollPayslips(dynamic employeeId) =>
      "$hrmsBaseURL/payroll/payslips/$employeeId";
  static String payrollPayslipDetail(dynamic payslipId) =>
      "$hrmsBaseURL/payroll/payslips/$payslipId/detail";
  static String payrollPayslipPdf(dynamic payslipId) =>
      "$hrmsBaseURL/payroll/payslips/$payslipId/pdf";

  static String hrmsProfile = "$hrmsBaseURL/profile";

  static String awards = "$hrmsBaseURL/awards";

  static String appSetting = "$hrmsBaseURL/customer/app_setting";
}