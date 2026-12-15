import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Put,
  Query,
  Req,
} from '@nestjs/common'
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger'
import { PositiveBigIntIdPipe } from '../common/pipes/positive-bigint-id.pipe'
import type { RequestWithContext } from '../common/types/request-with-context'
import {
  CategoryListQueryDto,
  CreateCategoryDto,
  UpdateCategoryDto,
  UpdateOrderDto,
} from './dto/ledger.dto'
import { LedgerService } from './ledger.service'

const userId = (request: RequestWithContext) => request.user!.id

@ApiTags('分类')
@ApiBearerAuth()
@Controller('categories')
export class CategoryController {
  constructor(private readonly service: LedgerService) {}

  @Get()
  list(
    @Req() request: RequestWithContext,
    @Query() query: CategoryListQueryDto,
  ) {
    return this.service.listCategories(
      userId(request),
      query.categoryType,
      query.ledgerId,
    )
  }

  @Post()
  create(
    @Req() request: RequestWithContext,
    @Body() dto: CreateCategoryDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.createCategory(userId(request), dto, ledgerId)
  }

  @Patch(':id')
  update(
    @Req() request: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Body() dto: UpdateCategoryDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.updateCategory(userId(request), id, dto, ledgerId)
  }

  @Put('order')
  order(
    @Req() request: RequestWithContext,
    @Body() dto: UpdateOrderDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.orderCategories(userId(request), dto, ledgerId)
  }

  @Delete(':id')
  remove(
    @Req() request: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.deleteCategory(userId(request), id, ledgerId)
  }
}
