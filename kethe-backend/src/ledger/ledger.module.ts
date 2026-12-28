import { ExportService } from './export.service'
import { UserModule } from '../user/user.module'
import { PersonalLedger } from './entities/personal-ledger.entity'
import { PersonalLedgerController } from './personal-ledger.controller'
import { PersonalLedgerService } from './personal-ledger.service'
import { IconModule } from '../icons/icon.module'
import { Merchant } from './entities/merchant.entity'
import { MerchantController } from './merchant.controller'
import { MerchantService } from './merchant.service'
import { ExpenseProject } from './entities/expense-project.entity'
import { ExpenseProjectController } from './expense-project.controller'
import { ExpenseProjectService } from './expense-project.service'
import { MemberController } from './member.controller'
import { MemberService } from './member.service'
import { Module } from '@nestjs/common'
import { TypeOrmModule } from '@nestjs/typeorm'
import { Member } from '../user/entities/member.entity'
import { Account } from '../user/entities/account.entity'
import { Category } from '../user/entities/category.entity'
import { AccountController } from './account.controller'
import { CategoryIconController } from './category-icon.controller'
import { CategoryController } from './category.controller'
import { CategoryIcon } from './entities/category-icon.entity'
import { Transaction } from './entities/transaction.entity'
import { ExportController } from './export.controller'
import { LedgerService } from './ledger.service'
import {
  BillController,
  DashboardController,
  ReportController,
} from './report.controllers'
import { ReportService } from './report.service'
import { TransactionController } from './transaction.controller'

@Module({
  imports: [
    IconModule,
    UserModule,
    TypeOrmModule.forFeature([
      Merchant,
      ExpenseProject,
      Account,
      Category,
      CategoryIcon,
      Transaction,
      PersonalLedger,
      Member,
    ]),
  ],
  controllers: [
    CategoryIconController,
    CategoryController,
    AccountController,
    MemberController,
    MerchantController,
    ExpenseProjectController,
    TransactionController,
    PersonalLedgerController,
    DashboardController,
    ReportController,
    BillController,
    ExportController,
  ],
  providers: [
    ExportService,
    MerchantService,
    ExpenseProjectService,
    LedgerService,
    ReportService,
    MemberService,
    PersonalLedgerService,
  ],
  exports: [LedgerService, ReportService],
})
export class LedgerModule {}
